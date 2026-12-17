import ActivityKit
import WidgetKit
import SwiftUI
import UIKit
/// Quick access only. No silent audio or invented background playback is used
/// to keep the process running. Stale snapshots are labelled explicitly.
/// Widget-extension entry point rendering the TV remote Live Activity on the
/// Lock Screen and Dynamic Island; tapping it opens the app.
@main
struct HutatsuLiveActivities: WidgetBundle {
    var body: some Widget {
        RemoteActivity()
        LocalActivity()
        ContinueWidget()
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

/// Continue-watching widget (ronde 75), Home Screen + Lock Screen.
/// Reads only the App Group snapshot Dart privacy-gated (titled
/// only on opt-in, generic for Kids/NSFW/adult-marked, cleared on
/// incognito/identity transition). Fail-closed: if the App Group
/// suite is unavailable (entitlement/provisioning missing) the
/// widget renders the generic placeholder, never stale data from
/// somewhere else. Tap opens the bare `hutatsu://continue` link;
/// Dart re-gates continue under the live profile.
struct ContinueEntry: TimelineEntry {
    let date: Date
    let title: String
    let sub: String
    let progress: Int
    let cover: UIImage?
    let isTitled: Bool
}

struct ContinueProvider: TimelineProvider {
    static let appGroup = "group.com.hutatsu.app"
    static let snapshotKey = "hutatsu.widget.snapshot"
    static let coverFile = "widget_cover.jpg"

    func placeholder(in context: Context) -> ContinueEntry {
        ContinueEntry(date: Date(), title: "Hutatsu", sub: "",
                      progress: 0, cover: nil, isTitled: false)
    }

    func getSnapshot(in context: Context,
                     completion: @escaping (ContinueEntry) -> Void) {
        completion(Self.readEntry())
    }

    func getTimeline(in context: Context,
                     completion: @escaping (Timeline<ContinueEntry>) -> Void) {
        // Dart reloads this timeline when the snapshot signature
        // changes; no periodic wakeups are invented here.
        completion(Timeline(entries: [Self.readEntry()], policy: .never))
    }

    /// Re-validates the snapshot at render time too: kind
    /// allowlist, caps, control stripping, cover only for titled.
    /// A corrupt or hand-edited suite value degrades to generic.
    static func readEntry() -> ContinueEntry {
        let generic = ContinueEntry(
            date: Date(), title: "Hutatsu", sub: "", progress: 0,
            cover: nil, isTitled: false)
        // Fix M1: no App Group container = no shared snapshot,
        // whatever a suite object might claim; render generic.
        guard FileManager.default.containerURL(
                  forSecurityApplicationGroupIdentifier: appGroup) != nil,
              let defaults = UserDefaults(suiteName: appGroup),
              let raw = defaults.dictionary(forKey: snapshotKey),
              let kind = raw["kind"] as? String,
              ["empty", "generic", "titled"].contains(kind),
              let rawTitle = raw["title"] as? String else {
            return generic
        }
        let title = clean(rawTitle, cap: 120)
        guard !title.isEmpty else { return generic }
        let sub = clean(raw["sub"] as? String ?? "", cap: 120)
        let rawProgress = (raw["progress"] as? NSNumber)?.intValue ?? 0
        var cover: UIImage?
        if kind == "titled",
           let container = FileManager.default.containerURL(
               forSecurityApplicationGroupIdentifier: appGroup) {
            let url = container.appendingPathComponent(coverFile)
            if let data = try? Data(contentsOf: url), data.count <= 512_000 {
                cover = UIImage(data: data)
            }
        }
        return ContinueEntry(
            date: Date(), title: title, sub: sub,
            progress: min(max(rawProgress, 0), 100),
            cover: cover, isTitled: kind == "titled")
    }

    private static func clean(_ value: String, cap: Int) -> String {
        let stripped = value.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) }
        return String(String.UnicodeScalarView(stripped).prefix(cap))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct ContinueWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ContinueEntry

    var body: some View {
        content
            .widgetURL(URL(string: "hutatsu://continue"))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            Text(entry.title).lineLimit(1)
        case .accessoryCircular:
            Gauge(value: Double(entry.progress), in: 0...100) {
                Image(systemName: "play.fill")
            } currentValueLabel: {
                Text("\(entry.progress)%").font(.caption2)
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title).font(.headline).lineLimit(1)
                if !entry.sub.isEmpty {
                    Text(entry.sub).font(.caption).lineLimit(1)
                }
                ProgressView(value: Double(entry.progress), total: 100)
                    .progressViewStyle(.linear)
            }
        default:
            // systemSmall / systemMedium
            ZStack(alignment: .bottomLeading) {
                if let cover = entry.cover {
                    Image(uiImage: cover)
                        .resizable()
                        .scaledToFill()
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.75)],
                        startPoint: .center, endPoint: .bottom)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if entry.cover == nil {
                        Image(systemName: "play.rectangle.fill")
                            .font(.title3)
                    }
                    Text(entry.title)
                        .font(.headline).lineLimit(2)
                        .foregroundColor(entry.cover == nil ? .primary : .white)
                    if !entry.sub.isEmpty {
                        Text(entry.sub)
                            .font(.caption).lineLimit(1)
                            .foregroundColor(
                                entry.cover == nil ? .secondary : .white)
                    }
                    ProgressView(value: Double(entry.progress), total: 100)
                        .progressViewStyle(.linear)
                }
                .padding(12)
            }
        }
    }
}

struct ContinueWidget: Widget {
    static let kind = "HutatsuContinueWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: ContinueProvider()) {
            entry in
            if #available(iOS 17.0, *) {
                ContinueWidgetView(entry: entry)
                    .containerBackground(for: .widget) { Color.black }
            } else {
                ContinueWidgetView(entry: entry)
            }
        }
        .configurationDisplayName("Hutatsu")
        .description("Continue watching")
        .supportedFamilies([
            .systemSmall, .systemMedium,
            .accessoryRectangular, .accessoryCircular, .accessoryInline,
        ])
    }
}
