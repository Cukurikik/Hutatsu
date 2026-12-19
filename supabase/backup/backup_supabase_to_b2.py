"""Scheduled Supabase Postgres backup to the private Backblaze B2 bucket.

Fail-closed by design (S3, owner gate): if any required credential or
config value is missing, the script exits 2 naming only the missing
variables -- no dump is taken and no network call is made. Credentials
come only from the environment (systemd EnvironmentFile, mode 600,
installed by the owner); they are never stored in this repo and never
printed. The database password reaches pg_dump through the PGPASSWORD
environment variable only, never through argv (visible in `ps`).

Flow: pg_dump (custom format) -> pg_restore --list sanity check ->
SHA-256/SHA-1 -> B2 native API authorize -> upload -> download the
object back and verify size + SHA-256 byte-for-byte -> retention prune
(only objects matching our strict name pattern, older than the
retention window, always keeping the newest BACKUP_KEEP_MIN).

Required env:
  B2_APPLICATION_KEY_ID, B2_APPLICATION_KEY   (or *_FILE variants)
  PGHOST, PGUSER, PGPASSWORD                  (or PGPASSWORD_FILE)
Optional env:
  B2_BUCKET_NAME        default "hutatsu-backup"
  PGPORT                default 5432
  PGDATABASE            default "postgres"
  BACKUP_DIR            default /var/backups/hutatsu-supabase
  BACKUP_RETENTION_DAYS default 30
  BACKUP_KEEP_MIN       default 7 (never prune below this many)
  BACKUP_MAX_BYTES      default 2 GiB

Usage:
  backup_supabase_to_b2.py           run one backup
  backup_supabase_to_b2.py --check   config presence only, no network
"""

import base64
from datetime import datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request

B2_AUTHORIZE_URL = "https://api.backblazeb2.com/b2api/v3/b2_authorize_account"
DEFAULT_BUCKET = "hutatsu-backup"
NAME_RE = re.compile(
    r"^supabase/hutatsu-supabase-(\d{8}T\d{6}Z)-([0-9a-f]{64})\.dump$"
)
BUCKET_RE = re.compile(r"^[a-z0-9][a-z0-9-]{4,48}[a-z0-9]$")


class BackupConfigError(Exception):
    """Missing/invalid configuration. Message carries names, not values."""


class BackupError(Exception):
    """Backup or verification failed. Message never carries credentials."""


def _value(env, name):
    """Env value, or the contents of <name>_FILE, stripped; '' if absent."""
    direct = (env.get(name) or "").strip()
    if direct:
        return direct
    path = (env.get(name + "_FILE") or "").strip()
    if path:
        try:
            return Path(path).read_text().strip()
        except OSError:
            return ""
    return ""


def load_config(env):
    """Validate config fail-closed; raise naming every missing variable."""
    config = {
        "key_id": _value(env, "B2_APPLICATION_KEY_ID"),
        "app_key": _value(env, "B2_APPLICATION_KEY"),
        "bucket": (env.get("B2_BUCKET_NAME") or DEFAULT_BUCKET).strip(),
        "pghost": (env.get("PGHOST") or "").strip(),
        "pgport": (env.get("PGPORT") or "5432").strip(),
        "pgdatabase": (env.get("PGDATABASE") or "postgres").strip(),
        "pguser": (env.get("PGUSER") or "").strip(),
        "pgpassword": _value(env, "PGPASSWORD"),
        "directory": (env.get("BACKUP_DIR")
                      or "/var/backups/hutatsu-supabase").strip(),
    }
    missing = []
    if not config["key_id"]:
        missing.append("B2_APPLICATION_KEY_ID")
    if not config["app_key"]:
        missing.append("B2_APPLICATION_KEY")
    if not config["pghost"]:
        missing.append("PGHOST")
    if not config["pguser"]:
        missing.append("PGUSER")
    if not config["pgpassword"]:
        missing.append("PGPASSWORD")
    if missing:
        raise BackupConfigError(
            "backup not configured; missing: " + ", ".join(missing)
            + " (owner gate: install via EnvironmentFile mode 600, "
            "never in the repo or chat)"
        )
    if not BUCKET_RE.match(config["bucket"]):
        raise BackupConfigError("B2_BUCKET_NAME is not a valid bucket name")
    for name, default in (("BACKUP_RETENTION_DAYS", 30),
                          ("BACKUP_KEEP_MIN", 7),
                          ("BACKUP_MAX_BYTES", 2 * 1024 * 1024 * 1024)):
        raw = (env.get(name) or "").strip()
        try:
            value = int(raw) if raw else default
        except ValueError:
            raise BackupConfigError(name + " must be an integer") from None
        if value <= 0:
            raise BackupConfigError(name + " must be positive")
        config[name.lower()] = value
    return config


def _request(open_url, url, *, method="GET", headers=None, data=None,
             timeout=120):
    request = urllib.request.Request(
        url, data=data, headers=headers or {}, method=method,
    )
    try:
        return open_url(request, timeout=timeout)
    except urllib.error.HTTPError as error:
        # Status only: response bodies are never echoed to logs.
        raise BackupError(
            f"B2 request failed ({method} {urllib.parse.urlparse(url).path}"
            f" -> HTTP {error.code})"
        ) from None
    except urllib.error.URLError as error:
        raise BackupError(f"B2 request failed: {error.reason}") from None


def _json(open_url, url, *, token=None, payload=None, headers=None):
    all_headers = {"content-type": "application/json"}
    if token:
        all_headers["authorization"] = token
    all_headers.update(headers or {})
    data = json.dumps(payload).encode() if payload is not None else None
    with _request(open_url, url, method="POST" if data else "GET",
                  headers=all_headers, data=data) as response:
        return json.loads(response.read())


def authorize(open_url, config):
    """Return (api_url, download_url, account_token, bucket_id)."""
    basic = base64.b64encode(
        f"{config['key_id']}:{config['app_key']}".encode()
    ).decode()
    auth = _json(open_url, B2_AUTHORIZE_URL,
                 headers={"authorization": "Basic " + basic})
    # v3 nests storage fields under apiInfo.storageApi; v2 is top-level.
    storage = (auth.get("apiInfo") or {}).get("storageApi") or auth
    api_url = storage.get("apiUrl")
    download_url = storage.get("downloadUrl")
    token = auth.get("authorizationToken")
    if not api_url or not download_url or not token:
        raise BackupError("B2 authorize response is incomplete")
    allowed = storage.get("allowed") or auth.get("allowed") or {}
    allowed_bucket = allowed.get("bucketName")
    if allowed_bucket:
        if allowed_bucket != config["bucket"]:
            raise BackupError(
                "B2 application key is restricted to a different bucket "
                f"than {config['bucket']}; refusing to upload"
            )
        bucket_id = allowed.get("bucketId")
        if not bucket_id:
            raise BackupError("B2 authorize response has no bucketId")
        return api_url, download_url, token, bucket_id
    # Unrestricted key: resolve the bucket id by exact name.
    account_id = auth.get("accountId")
    if not account_id:
        raise BackupError("B2 authorize response has no accountId")
    listed = _json(open_url, f"{api_url}/b2api/v3/b2_list_buckets",
                   token=token, payload={"accountId": account_id})
    for bucket in listed.get("buckets", []):
        if bucket.get("bucketName") == config["bucket"]:
            return api_url, download_url, token, bucket["bucketId"]
    raise BackupError(f"B2 bucket {config['bucket']} not found")


def _hashes(path):
    sha256 = hashlib.sha256()
    sha1 = hashlib.sha1()
    with path.open("rb") as handle:
        while chunk := handle.read(1024 * 1024):
            sha256.update(chunk)
            sha1.update(chunk)
    return sha256.hexdigest(), sha1.hexdigest()


def prune(open_url, api_url, token, bucket_id, config, now, current_name):
    """Delete only our own expired objects; keep the newest keep_min."""
    files = []
    start = None
    while True:
        payload = {"bucketId": bucket_id, "prefix": "supabase/",
                   "maxFileCount": 1000}
        if start:
            payload["startFileName"] = start
        page = _json(open_url, f"{api_url}/b2api/v3/b2_list_file_names",
                     token=token, payload=payload)
        files.extend(page.get("files", []))
        start = page.get("nextFileName")
        if not start:
            break
    ours = []
    for entry in files:
        match = NAME_RE.match(entry.get("fileName", ""))
        if match:
            ours.append((match.group(1), entry["fileName"],
                         entry.get("fileId")))
    ours.sort(reverse=True)  # newest stamp first
    cutoff = (now - timedelta(days=config["backup_retention_days"])
              ).strftime("%Y%m%dT%H%M%SZ")
    deleted = 0
    for index, (stamp, name, file_id) in enumerate(ours):
        if index < config["backup_keep_min"]:
            continue
        if name == current_name or stamp >= cutoff or not file_id:
            continue
        _json(open_url, f"{api_url}/b2api/v3/b2_delete_file_version",
              token=token, payload={"fileName": name, "fileId": file_id})
        deleted += 1
    return deleted


def backup(env=None, run=subprocess.run, open_url=urllib.request.urlopen,
           now=None):
    """Run one backup; return the verified object name."""
    env = os.environ if env is None else env
    config = load_config(env)  # fail-closed before dump or network
    now = now or datetime.now(timezone.utc)
    os.umask(0o077)
    directory = Path(config["directory"])
    directory.mkdir(parents=True, exist_ok=True)
    stamp = now.strftime("%Y%m%dT%H%M%SZ")
    with tempfile.TemporaryDirectory(prefix="supabase-", dir=directory) as work:
        dump = Path(work) / "database.dump"
        # pg_dump child gets PG* only; B2 credentials stay out of it.
        pg_env = {k: v for k, v in os.environ.items()
                  if not k.startswith("B2_")}
        pg_env.update({
            "PGHOST": config["pghost"],
            "PGPORT": config["pgport"],
            "PGDATABASE": config["pgdatabase"],
            "PGUSER": config["pguser"],
            "PGPASSWORD": config["pgpassword"],
            "PGSSLMODE": (env.get("PGSSLMODE") or "require").strip(),
        })
        run(["pg_dump", "--format=custom", "--no-owner", "--no-privileges",
             "--file", str(dump)], check=True, env=pg_env)
        run(["pg_restore", "--list", str(dump)], check=True,
            stdout=subprocess.DEVNULL)
        size = dump.stat().st_size
        if not 0 < size <= config["backup_max_bytes"]:
            raise BackupError(
                f"database dump size {size} outside allowed range "
                f"(max {config['backup_max_bytes']})"
            )
        sha256, sha1 = _hashes(dump)
        name = f"supabase/hutatsu-supabase-{stamp}-{sha256}.dump"

        api_url, download_url, token, bucket_id = authorize(open_url, config)
        upload = _json(open_url, f"{api_url}/b2api/v3/b2_get_upload_url",
                       token=token, payload={"bucketId": bucket_id})
        upload_url = upload.get("uploadUrl")
        upload_token = upload.get("authorizationToken")
        if not upload_url or not upload_token:
            raise BackupError("B2 get_upload_url response is incomplete")
        with dump.open("rb") as body:
            with _request(open_url, upload_url, method="POST", data=body,
                          timeout=1800, headers={
                              "authorization": upload_token,
                              "x-bz-file-name": urllib.parse.quote(name, safe=""),
                              "content-type": "application/octet-stream",
                              "content-length": str(size),
                              "x-bz-content-sha1": sha1,
                              "x-bz-info-sha256": sha256,
                          }) as response:
                stored = json.loads(response.read())
        if (stored.get("fileName") != name
                or stored.get("contentLength") != size
                or stored.get("contentSha1") != sha1):
            raise BackupError("B2 did not confirm the uploaded backup")

        # Round-trip: download the object back and verify checksum.
        url = (f"{download_url}/file/{config['bucket']}/"
               + urllib.parse.quote(name))
        digest = hashlib.sha256()
        downloaded = 0
        with _request(open_url, url, timeout=1800,
                      headers={"authorization": token}) as response:
            while chunk := response.read(1024 * 1024):
                digest.update(chunk)
                downloaded += len(chunk)
        if downloaded != size or digest.hexdigest() != sha256:
            raise BackupError(
                "downloaded backup checksum differs from the dump; "
                "object left in place for inspection, retention skipped"
            )
        print(f"verified {name} ({size} bytes, sha256 {sha256})")
        try:
            deleted = prune(open_url, api_url, token, bucket_id, config,
                            now, name)
        except BackupError as error:
            raise BackupError(
                f"backup verified but retention failed: {error}"
            ) from None
        print(f"retention: deleted {deleted} expired backup(s), "
              f"keep newest {config['backup_keep_min']}, "
              f"window {config['backup_retention_days']}d")
    return name


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if argv == ["--check"]:
        try:
            config = load_config(os.environ)
        except BackupConfigError as error:
            print(str(error), file=sys.stderr)
            return 2
        print(f"config present: bucket={config['bucket']} "
              f"retention={config['backup_retention_days']}d "
              f"keep_min={config['backup_keep_min']} "
              "(no network call made)")
        return 0
    if argv:
        print("usage: backup_supabase_to_b2.py [--check]", file=sys.stderr)
        return 2
    try:
        backup()
    except BackupConfigError as error:
        print(str(error), file=sys.stderr)
        return 2
    except BackupError as error:
        print(str(error), file=sys.stderr)
        return 1
    except (OSError, subprocess.CalledProcessError) as error:
        # Command lines here never carry the password (env only).
        print(f"backup failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
