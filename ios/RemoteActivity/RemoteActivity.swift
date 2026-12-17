import ActivityKit
import WidgetKit
import SwiftUI
/// Quick access only. No silent audio or invented background playback is used
/// to keep the process running. Stale snapshots are labelled explicitly.
/// Widget-extension entry point rendering the TV remote Live Activity on the
/// Lock Screen and Dynamic Island; tapping it opens the app.
@main
struct HutatsuLiveActivities: WidgetBundle {
    var body: some Widget {
        RemoteActivity()
        LocalActivity()
    }
}

/// TV-remote Live Activity (pre-ronde-72, unchanged rendering).
struct RemoteActivity: Widget {
    /// Lock Screen banner plus expanded, compact and minimal Dynamic Island layouts.
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RemoteActivityAttributes.self) { context in
            HStack {
                Image(systemName: "tv")
                VStack(alignment: .leading) {
                    Text(context.state.title).font(.headline).lineLimit(1)
                    Text(context.isStale ? context.state.staleLabel : context.state.episode).font(.caption).lineLimit(1)
                }
                Spacer()
                Image(systemName: "arrow.up.right.square")
            }
            .padding()
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "tv") }
                DynamicIslandExpandedRegion(.center) {
                    VStack {
                        Text(context.state.title).font(.headline).lineLimit(1)
                        Text(context.state.episode).font(.caption).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.isStale ? context.state.staleLabel : "Hutatsu • \(context.state.tvRemoteLabel)")
                        .font(.caption)
                }
            } compactLeading: {
                Image(systemName: "tv")
            } compactTrailing: {
                Image(systemName: context.isStale ? "arrow.up.right" : context.state.playing ? "play.fill" : "pause.fill")
            } minimal: {
                Image(systemName: "tv")
            }
            .keylineTint(.pink)
        }
    }
}

/// Local download/playback Live Activity (ronde 72). Renders only what Dart
/// already privacy-gated; stale snapshots say so instead of inventing an ETA.
struct LocalActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LocalActivityAttributes.self) { context in
            HStack {
                Image(systemName: context.state.kind == "playback" ? "play.rectangle.fill" : "arrow.down.circle.fill")
                VStack(alignment: .leading) {
                    Text(context.state.title).font(.headline).lineLimit(1)
                    Text(context.isStale ? context.state.staleLabel : context.state.subtitle)
                        .font(.caption).lineLimit(1)
                    if context.state.progress >= 0 {
                        ProgressView(value: min(max(context.state.progress, 0), 1), total: 1)
                            .progressViewStyle(.linear)
                    }
                }
                Spacer()
                Image(systemName: "arrow.up.right.square")
            }
            .padding()
            .activityBackgroundTint(.black)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.state.kind == "playback" ? "play.rectangle.fill" : "arrow.down.circle.fill")
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack {
                        Text(context.state.title).font(.headline).lineLimit(1)
                        Text(context.isStale ? context.state.staleLabel : context.state.subtitle)
                            .font(.caption).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.progress >= 0 {
                        ProgressView(value: min(max(context.state.progress, 0), 1), total: 1)
                            .progressViewStyle(.linear)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.kind == "playback" ? "play.fill" : "arrow.down")
            } compactTrailing: {
                if context.state.progress >= 0 {
                    Text("\(min(max(Int((min(max(context.state.progress, 0), 1) * 100).rounded()), 0), 100))%")
                        .font(.caption2)
                } else if context.state.kind == "playback" {
                    Image(systemName: context.state.playing ? "play.fill" : "pause.fill")
                } else {
                    Image(systemName: "ellipsis")
                }
            } minimal: {
                Image(systemName: context.state.kind == "playback" ? "play.fill" : "arrow.down")
            }
            .keylineTint(.pink)
        }
    }
}
