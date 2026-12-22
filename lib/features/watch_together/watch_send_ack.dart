/// AY21: honest delivery result for a realtime broadcast send.
///
/// The room channel is configured with server ack, so a send is
/// only [acked] when the realtime server confirmed receipt.
/// Anything else — timeout, error, gate closed before sending —
/// is not delivered and must never be presented as sent.
enum WatchSendAck {
  acked,
  timedOut,
  rejected,
  gateClosed;

  bool get delivered => this == WatchSendAck.acked;
}

/// Maps a realtime `ChannelResponse` name to [WatchSendAck].
/// Unknown/absent responses are [WatchSendAck.rejected], never
/// assumed delivered.
WatchSendAck watchSendAckFromName(String? name) => switch (name) {
      'ok' => WatchSendAck.acked,
      'timedOut' => WatchSendAck.timedOut,
      _ => WatchSendAck.rejected,
    };
