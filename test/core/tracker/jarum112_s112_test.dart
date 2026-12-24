import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/discord/discord_gateway.dart';
import 'package:hutatsu/core/tracker/relay/tracker_blob.dart';

void main() {
  group('jarum112 discord gateway num mentah', () {
    test('seq sah utuh, non-finite/bukan-num/negatif null', () {
      expect(discordGatewaySeq(42), 42);
      expect(discordGatewaySeq(42.9), 42);
      expect(discordGatewaySeq(double.infinity), isNull);
      expect(discordGatewaySeq(double.nan), isNull);
      expect(discordGatewaySeq('42'), isNull);
      expect(discordGatewaySeq(-1), isNull);
      expect(discordGatewaySeq(null), isNull);
    });

    test('heartbeat sah utuh, malformed/non-finite/tak-positif null', () {
      expect(discordHeartbeatIntervalMs({'heartbeat_interval': 41250}), 41250);
      expect(discordHeartbeatIntervalMs({'heartbeat_interval': 41250.9}), 41250);
      expect(
        discordHeartbeatIntervalMs({'heartbeat_interval': double.infinity}),
        isNull,
      );
      expect(discordHeartbeatIntervalMs({'heartbeat_interval': '41250'}), isNull);
      expect(discordHeartbeatIntervalMs({'heartbeat_interval': 0}), isNull);
      expect(discordHeartbeatIntervalMs({'heartbeat_interval': -5}), isNull);
      expect(discordHeartbeatIntervalMs(null), isNull);
      expect(discordHeartbeatIntervalMs('x'), isNull);
      expect(discordHeartbeatIntervalMs(const {}), isNull);
    });
  });

  group('jarum112 tracker_blob version cast mentah', () {
    test('version non-finite/bukan-num jadi 0, trackers sah utuh', () {
      final inf = TrackerBlob.fromJson({
        'v': double.infinity,
        'trackers': {
          'mal': {'user': 'x'},
        },
      });
      expect(inf.version, 0);
      expect(inf.trackers['mal'], {'user': 'x'});
      expect(TrackerBlob.fromJson({'v': '1'}).version, 0);
      expect(TrackerBlob.fromJson({'v': true}).version, 0);
      expect(TrackerBlob.decode('{"v":1e999,"trackers":{}}').version, 0);
    });

    test('version sah utuh termasuk truncasi double lama', () {
      expect(TrackerBlob.fromJson({'v': 1}).version, 1);
      expect(TrackerBlob.fromJson({'v': 2.9}).version, 2);
      expect(TrackerBlob.fromJson(const {}).version, 0);
      expect(TrackerBlob.fromJson({'v': null}).version, 0);
    });
  });
}
