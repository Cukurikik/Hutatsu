import hashlib
import io
import json
import pathlib
import sys
import tempfile
import unittest
from datetime import datetime, timezone
from urllib.parse import unquote, urlparse

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]
                       / "supabase" / "backup"))

NOW = datetime(2026, 12, 19, 3, 45, tzinfo=timezone.utc)


def env_for(directory, **overrides):
    env = {
        "B2_APPLICATION_KEY_ID": "test-key-id",
        "B2_APPLICATION_KEY": "test-app-key",
        "PGHOST": "db.example.supabase.co",
        "PGUSER": "postgres",
        "PGPASSWORD": "test-db-password",
        "BACKUP_DIR": directory,
    }
    env.update(overrides)
    return env


class FakeResponse:
    def __init__(self, body):
        self.body = body

    def __enter__(self):
        return self

    def __exit__(self, *_):
        return None

    def read(self, size=-1):
        if size < 0:
            body, self.body = self.body, b""
            return body
        body, self.body = self.body[:size], self.body[size:]
        return body


class FakeB2:
    """In-memory B2 native API: authorize/upload/download/list/delete."""

    def __init__(self, allowed_bucket="hutatsu-backup"):
        self.objects = {}  # name -> bytes
        self.deleted = []
        self.allowed_bucket = allowed_bucket
        self.corrupt_download = False
        self.calls = []

    def open_url(self, request, **_):
        url = request.full_url
        path = urlparse(url).path
        self.calls.append(path)
        if path.endswith("b2_authorize_account"):
            return FakeResponse(json.dumps({
                "accountId": "acct",
                "authorizationToken": "account-token",
                "apiInfo": {"storageApi": {
                    "apiUrl": "https://api.example",
                    "downloadUrl": "https://dl.example",
                    "allowed": {"bucketId": "bucket-1",
                                "bucketName": self.allowed_bucket},
                }},
            }).encode())
        if path.endswith("b2_get_upload_url"):
            return FakeResponse(json.dumps({
                "uploadUrl": "https://up.example/upload",
                "authorizationToken": "upload-token",
            }).encode())
        if path == "/upload":
            name = unquote(request.headers["X-bz-file-name"])
            data = request.data.read()
            self.objects[name] = data
            return FakeResponse(json.dumps({
                "fileName": name,
                "contentLength": len(data),
                "contentSha1": hashlib.sha1(data).hexdigest(),
            }).encode())
        if path.startswith("/file/hutatsu-backup/"):
            name = unquote(path[len("/file/hutatsu-backup/"):])
            data = self.objects[name]
            if self.corrupt_download:
                data = b"corrupt"
            return FakeResponse(data)
        if path.endswith("b2_list_file_names"):
            files = [{"fileName": n, "fileId": "id-" + n}
                     for n in sorted(self.objects)]
            return FakeResponse(json.dumps({"files": files}).encode())
        if path.endswith("b2_delete_file_version"):
            payload = json.loads(request.data)
            self.deleted.append(payload["fileName"])
            del self.objects[payload["fileName"]]
            return FakeResponse(b"{}")
        raise AssertionError(f"unexpected B2 call: {path}")


def fake_run_factory(dump_bytes=b"db-dump"):
    commands = []

    def run(command, **kwargs):
        commands.append((command, kwargs))
        if command[0] == "pg_dump":
            pathlib.Path(
                command[command.index("--file") + 1]).write_bytes(dump_bytes)
        elif command[0] != "pg_restore":
            raise AssertionError(f"unexpected command: {command[0]}")

    return run, commands


class BackupSupabaseToB2Test(unittest.TestCase):
    def test_missing_b2_key_fails_closed_before_dump_or_network(self):
        from backup_supabase_to_b2 import BackupConfigError, backup

        b2 = FakeB2()
        run, commands = fake_run_factory()
        with tempfile.TemporaryDirectory() as directory:
            env = env_for(directory)
            del env["B2_APPLICATION_KEY"]
            with self.assertRaises(BackupConfigError) as caught:
                backup(env, run=run, open_url=b2.open_url, now=NOW)
        self.assertIn("B2_APPLICATION_KEY", str(caught.exception))
        self.assertNotIn("test-app-key", str(caught.exception))
        self.assertEqual(commands, [])
        self.assertEqual(b2.calls, [])

    def test_upload_download_checksum_and_retention(self):
        from backup_supabase_to_b2 import backup

        b2 = FakeB2()
        # 8 old backups + 1 unrelated object. keep_min=7, window 30d:
        # sorted newest-first the fresh upload + 6 newest old survive;
        # the 2 oldest expired ones are pruned; unrelated untouched.
        for day in range(1, 9):
            stamp = f"202610{day:02d}T034500Z"
            digest = hashlib.sha256(stamp.encode()).hexdigest()
            b2.objects[f"supabase/hutatsu-supabase-{stamp}-{digest}.dump"] = b"x"
        b2.objects["other/keep-me.txt"] = b"keep"
        run, commands = fake_run_factory()
        with tempfile.TemporaryDirectory() as directory:
            name = backup(env_for(directory), run=run,
                          open_url=b2.open_url, now=NOW)
        self.assertTrue(name.startswith(
            "supabase/hutatsu-supabase-20261219T034500Z-"))
        self.assertIn(name, b2.objects)
        self.assertEqual(len(b2.deleted), 2)
        self.assertIn("other/keep-me.txt", b2.objects)
        # Password travels via env only, never argv.
        pg_dump = commands[0][0]
        self.assertNotIn("test-db-password", " ".join(pg_dump))
        self.assertEqual(commands[0][1]["env"]["PGPASSWORD"],
                         "test-db-password")

    def test_corrupt_download_fails_and_skips_retention(self):
        from backup_supabase_to_b2 import BackupError, backup

        b2 = FakeB2()
        b2.corrupt_download = True
        run, _ = fake_run_factory()
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(BackupError):
                backup(env_for(directory), run=run,
                       open_url=b2.open_url, now=NOW)
        self.assertEqual(b2.deleted, [])
        self.assertNotIn("/b2api/v3/b2_list_file_names", b2.calls)

    def test_key_restricted_to_other_bucket_refuses_upload(self):
        from backup_supabase_to_b2 import BackupError, backup

        b2 = FakeB2(allowed_bucket="someone-elses-bucket")
        run, _ = fake_run_factory()
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(BackupError):
                backup(env_for(directory), run=run,
                       open_url=b2.open_url, now=NOW)
        self.assertEqual(b2.objects, {})

    def test_check_mode_names_missing_without_values(self):
        import backup_supabase_to_b2 as module

        env = {"B2_APPLICATION_KEY_ID": "secret-id-value"}
        stderr = io.StringIO()
        old_env, old_stderr = module.os.environ, sys.stderr
        module.os.environ = env
        sys.stderr = stderr
        try:
            code = module.main(["--check"])
        finally:
            module.os.environ, sys.stderr = old_env, old_stderr
        self.assertEqual(code, 2)
        self.assertIn("B2_APPLICATION_KEY", stderr.getvalue())
        self.assertNotIn("secret-id-value", stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
