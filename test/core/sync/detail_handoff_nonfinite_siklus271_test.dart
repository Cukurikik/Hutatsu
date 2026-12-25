import "package:flutter_test/flutter_test.dart";
import "package:hutatsu/core/sync/detail_handoff.dart";

Map<String, dynamic> _base() => {
      "_kind": "detail_handoff",
      "v": 1,
      "source_id": "src1",
      "item_id": "show1",
      "item_url": "https://example.com/show1",
      "title": "Judul",
      "type": "anime",
      "is_adult": false,
      "episode_number": 7,
      "season": 1,
      "tab": 1,
      "scroll_fraction": 0,
      "category": "sub",
      "origin": "phone",
      "origin_device_id": "dev1",
      "updated_at_ms": 1700000000000,
    };

void main() {
  test("non-finite season/tab fall back to defaults, updated is malformed",
      () {
    for (final bad in [double.infinity, double.negativeInfinity, double.nan]) {
      final s = DetailHandoff.fromPayload(_base()..["season"] = bad);
      expect(s, isNotNull);
      expect(s!.season, 1);
      final t = DetailHandoff.fromPayload(_base()..["tab"] = bad);
      expect(t, isNotNull);
      expect(t!.tab, 0);
      expect(DetailHandoff.fromPayload(_base()..["updated_at_ms"] = bad),
          isNull);
    }
  });

  test("finite values keep exact parse and clamps", () {
    final h = DetailHandoff.fromPayload(_base());
    expect(h, isNotNull);
    expect(h!.season, 1);
    expect(h.tab, 1);
    expect(h.updatedAtMs, 1700000000000);
    expect(h.episodeNumber, 7.0);
    expect(DetailHandoff.fromPayload(_base()..["season"] = 2.9)!.season, 2);
    expect(DetailHandoff.fromPayload(_base()..["season"] = -5)!.season, 1);
    expect(DetailHandoff.fromPayload(_base()..["tab"] = 99)!.tab, 2);
    expect(
        DetailHandoff.fromPayload(_base()..["updated_at_ms"] = 1700000000000.9)!
            .updatedAtMs,
        1700000000000);
  });
}
