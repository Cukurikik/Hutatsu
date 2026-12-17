#if os(iOS)
import ActivityKit
import Foundation

/// Shared app/extension schema for TV remote quick access.
/// Compiled into both the Runner app (which starts/updates the Live Activity)
/// and the RemoteActivity widget extension (which renders it), so keep them in sync.
@available(iOS 16.2, *)
struct RemoteActivityAttributes: ActivityAttributes {
    /// Live state pushed from `remoteSnapshot` while the phone controls the TV.
    struct ContentState: Codable, Hashable {
        /// Show title playing on the TV.
        var title: String
        /// Episode label, or a generic "TV remote" caption.
        var episode: String
        /// Whether the TV player is currently playing (drives the play/pause glyph).
        var playing: Bool
    }
    /// Fixed activity label set when the activity is requested.
    var name: String
}
/// Shared app/extension schema for LOCAL download/playback Live Activity
/// (ronde 72). Deliberately a separate ActivityAttributes type from
/// [RemoteActivityAttributes]: ending the TV-remote activity must never end
/// the local one and vice versa. No cover URL, stream URL or token ever
/// enters ContentState; titles arrive already privacy-gated from Dart
/// (generic by default, see LocalLiveActivity).
@available(iOS 16.2, *)
struct LocalActivityAttributes: ActivityAttributes {
    /// Live state pushed from Dart  snapshots.
    struct ContentState: Codable, Hashable {
        /// "download" or "playback".
        var kind: String
        /// Privacy-gated headline (generic unless proven-safe + opt-in).
        var title: String
        /// Localized status line from Dart (percent/count/paused...).
        var subtitle: String
        /// 0...1 when honestly measurable, -1 when indeterminate.
        var progress: Double
        /// Playback only: currently playing (drives the glyph).
        var playing: Bool
    }
    /// Fixed activity label set when the activity is requested.
    var name: String
}
#endif
