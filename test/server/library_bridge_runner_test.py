import pathlib
import sys
import unittest
from datetime import datetime, timezone

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "server" / "sync"))
from library_bridge import (
    LibraryBridge, LibraryEvent, PostgresLibraryDatabase, TABLE_FIELDS,
    normalize_row_data,
)
import json


class LibraryEventTest(unittest.TestCase):
    def test_key_is_stable_regardless_of_json_property_order(self):
        now = datetime.now(timezone.utc)
        first = LibraryEvent(
            "supabase", 1, "mylist", "user", "",
            {"source_id": "source", "item_id": "item"},
            "upsert", {}, now,
        )
        second = LibraryEvent(
            "vps", 2, "mylist", "user", "",
            {"item_id": "item", "source_id": "source"},
            "delete", None, now,
        )
        self.assertEqual(first.key, second.key)

    def test_only_six_user_edited_tables_are_replayed(self):
        self.assertEqual(set(TABLE_FIELDS), {
            "mylist", "profile_mylist", "list_categories",
            "profile_list_categories", "mylist_categories",
            "profile_mylist_categories",
        })
        # Koleksi Cerdas v2 evidence replays on both mylist tables.
        for table in ("mylist", "profile_mylist"):
            for field in ("release_year", "is_adult", "imdb_id",
                          "genres", "score", "saved_from"):
                self.assertIn(field, TABLE_FIELDS[table])
        self.assertNotIn("mylist_sync_clock", TABLE_FIELDS)
        self.assertNotIn("mylist_sync_tombstones", TABLE_FIELDS)

    def test_new_source_event_is_applied_to_both_sides(self):
        event = LibraryEvent(
            "supabase", 1, "mylist", "user", "",
            {"source_id": "source", "item_id": "item"},
            "upsert", {}, datetime.now(timezone.utc),
        )
        source = _Endpoint(event)
        vps = _Endpoint(None)
        state = _State()
        self.assertTrue(LibraryBridge(source, vps, state).process_once())
        self.assertEqual(source.applied, [event])
        self.assertEqual(vps.applied, [event])

    def test_stale_event_is_overwritten_by_the_winner_on_both_sides(self):
        now = datetime.now(timezone.utc)
        key = {"source_id": "source", "item_id": "item"}
        stale = LibraryEvent("supabase", 2, "mylist", "user", "",
                             key, "upsert", {}, now)
        winner = LibraryEvent("vps", 1, "mylist", "user", "",
                              key, "delete", None, now.replace(year=now.year + 1))
        source = _Endpoint(stale)
        vps = _Endpoint(None)
        state = _State(previous=winner)
        self.assertTrue(LibraryBridge(source, vps, state).process_once())
        self.assertEqual(source.applied, [winner])
        self.assertEqual(vps.applied, [winner])

    def test_concurrent_edits_converge_on_the_newer_event(self):
        now = datetime.now(timezone.utc)
        key = {"source_id": "source", "item_id": "item"}
        older = LibraryEvent("supabase", 1, "mylist", "user", "",
                             key, "upsert", {"added_at": 1}, now)
        newer = LibraryEvent("vps", 2, "mylist", "user", "",
                             key, "delete", None, now.replace(year=now.year + 1))
        source = _Endpoint(older)
        vps = _Endpoint(newer)
        bridge = LibraryBridge(source, vps, _State())
        self.assertTrue(bridge.process_once())
        self.assertTrue(bridge.process_once())
        self.assertIs(source.applied[-1], newer)
        self.assertIs(vps.applied[-1], newer)


class PreMigrationBridgeTest(unittest.TestCase):
    # row_data captured before the smart-fields migration: none
    # of the new keys. Replay must neither jam on the NOT NULL
    # is_adult column nor null-clobber landed smart evidence.
    OLD_ROW = {
        "user_key": "user", "source_id": "src", "item_id": "item",
        "title": "T", "cover": None, "cover_headers": None,
        "url": "u", "type": "anime", "status": "watching",
        "added_at": 123,
    }

    def _apply(self, table, row, profile_scope=""):
        connection = _FakeConnection()
        db = PostgresLibraryDatabase(connection, "vps")
        key_data = {"source_id": "src", "item_id": "item"}
        if table.startswith("profile_"):
            row = {**row, "profile_id": profile_scope}
        event = LibraryEvent(
            "supabase", 1, table, "user", profile_scope,
            key_data, "upsert", row, datetime.now(timezone.utc),
        )
        db.apply(event)
        return connection.cursor_obj.calls

    def test_normalize_missing_or_null_is_adult_to_false(self):
        self.assertIs(
            normalize_row_data("mylist", dict(self.OLD_ROW))["is_adult"],
            False,
        )
        self.assertIs(
            normalize_row_data(
                "profile_mylist", {**self.OLD_ROW, "is_adult": None}
            )["is_adult"],
            False,
        )
        # A stated mark is untouched; other tables pass through.
        self.assertIs(
            normalize_row_data(
                "mylist", {**self.OLD_ROW, "is_adult": True}
            )["is_adult"],
            True,
        )
        other = {"id": "x"}
        self.assertIs(normalize_row_data("list_categories", other), other)

    def test_old_row_replays_with_coalesce_and_adult_or(self):
        for table, scope in (("mylist", ""), ("profile_mylist", "kid")):
            calls = self._apply(table, dict(self.OLD_ROW), scope)
            sql, params = calls[-1]
            payload = json.loads(params[0])
            # No explicit NULL into the NOT NULL column.
            self.assertIs(payload["is_adult"], False)
            # Nullable smart fields coalesce against the existing
            # row; is_adult ORs; plain fields stay last-writer.
            for field in ("release_year", "imdb_id", "genres",
                          "score", "saved_from"):
                self.assertIn(
                    f"{field} = coalesce(", sql, f"{table}.{field}")
                self.assertIn(f"{table}.{field})", sql)
            self.assertIn(
                "is_adult = coalesce(excluded.is_adult, false) "
                f"or coalesce({table}.is_adult, false)", sql)
            self.assertIn("title = excluded.title", sql)
            self.assertIn("status = excluded.status", sql)

    def test_null_is_adult_row_replays_the_same(self):
        calls = self._apply(
            "mylist", {**self.OLD_ROW, "is_adult": None, "release_year": None})
        payload = json.loads(calls[-1][1][0])
        self.assertIs(payload["is_adult"], False)


class _FakeCursor:
    def __init__(self):
        self.calls = []

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def execute(self, sql, params=None):
        self.calls.append((sql, params))


class _FakeConnection:
    def __init__(self):
        self.cursor_obj = _FakeCursor()

    def __enter__(self):
        return self

    def __exit__(self, *args):
        return False

    def cursor(self):
        return self.cursor_obj


class _Endpoint:
    def __init__(self, event):
        self.event = event
        self.applied = []

    def next_event(self, after):
        if self.event is not None and self.event.id > after:
            return self.event
        return None

    def apply(self, event):
        self.applied.append(event)


class _State:
    def __init__(self, previous=None):
        self.previous = previous
        self.cursors = {}

    def cursor(self, origin):
        return self.cursors.get(origin, 0)

    def latest(self, _):
        return self.previous

    def commit(self, processed, winner):
        self.previous = winner
        self.cursors[processed.origin] = processed.id


if __name__ == "__main__":
    unittest.main()
