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
        /// Localized stale label from Dart (ronde 72); the extension
        /// carries no strings of its own that could drift.
        var staleLabel: String = "Open Hutatsu to reconnect"
        /// Localized generic "TV remote" caption from Dart.
        var tvRemoteLabel: String = "TV remote"

        init(title: String, episode: String, playing: Bool,
             staleLabel: String = "Open Hutatsu to reconnect",
             tvRemoteLabel: String = "TV remote") {
            self.title = title
            self.episode = episode
            self.playing = playing
            self.staleLabel = staleLabel
            self.tvRemoteLabel = tvRemoteLabel
        }

        // Tolerant decode: an activity persisted by an older build has
        // no label fields and must still render, not fail to decode.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = try c.decode(String.self, forKey: .title)
            episode = try c.decode(String.self, forKey: .episode)
            playing = try c.decode(Bool.self, forKey: .playing)
            staleLabel = try c.decodeIfPresent(String.self, forKey: .staleLabel)
                ?? "Open Hutatsu to reconnect"
            tvRemoteLabel = try c.decodeIfPresent(String.self, forKey: .tvRemoteLabel)
                ?? "TV remote"
        }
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
        /// Localized stale label from Dart (ronde 72).
        var staleLabel: String = "Open Hutatsu to refresh"

        init(kind: String, title: String, subtitle: String,
             progress: Double, playing: Bool,
             staleLabel: String = "Open Hutatsu to refresh") {
            self.kind = kind
            self.title = title
            self.subtitle = subtitle
            self.progress = progress
            self.playing = playing
            self.staleLabel = staleLabel
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            kind = try c.decode(String.self, forKey: .kind)
            title = try c.decode(String.self, forKey: .title)
            subtitle = try c.decode(String.self, forKey: .subtitle)
            progress = try c.decode(Double.self, forKey: .progress)
            playing = try c.decode(Bool.self, forKey: .playing)
            staleLabel = try c.decodeIfPresent(String.self, forKey: .staleLabel)
                ?? "Open Hutatsu to refresh"
        }
    }
    /// Fixed activity label set when the activity is requested.
    var name: String
}
#endif
