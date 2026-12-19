import Foundation
import Flutter
import UIKit
import Security
import AVFoundation
import Darwin
#if os(iOS)
import ActivityKit
import AppIntents
import BackgroundTasks
import CoreSpotlight
import Network
import UniformTypeIdentifiers
import WidgetKit
#endif

/// Shared by iOS and tvOS. Transport/authentication live in Dart; this bridge
/// owns Keychain, Bonjour and (on iPhone/iPad) camera presentation.
/// Dart talks to it over the `zangetsu/apple_companion` method channel; every
/// call is handled on the main thread and answers exactly once.
final class AppleCompanionServices: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    /// Keeps the registered bridge alive; the channel handler alone does not own it.
    private static var retained: AppleCompanionServices?
    /// Active Bonjour browser while a phone-side `discover` call is running.
    private var browser: NetServiceBrowser?
    /// The TV's advertised `_zangetsu-remote._tcp` service, if published.
    private var published: NetService?
    /// Services found during discovery, retained until their addresses resolve.
    private var services: [NetService] = []
    /// Discovered TVs as `name`/`address`/`deviceId` maps returned to Dart.
    private var found: [[String: String]] = []
    /// Pending `discover` result; non-nil means a search is in progress.
    private var discoveryResult: FlutterResult?
    /// Controller used to present the QR scanner; falls back to the key window's root.
    private weak var presenter: UIViewController?
    /// tvOS-only handler for `player`/`stream` calls (method, arguments, result); nil on iPhone.
    private let player: ((String, [String: Any], @escaping FlutterResult) -> Void)?
    /// Creates a bridge; use `register` instead so the instance is retained.
    init(presenter: UIViewController?, player: ((String, [String: Any], @escaping FlutterResult) -> Void)?) {
        self.presenter = presenter; self.player = player
    }
    /// Retains one native bridge for the Flutter engine and optional TV player handler.
    static func register(messenger: FlutterBinaryMessenger, presenter: UIViewController?,
                         player: ((String, [String: Any], @escaping FlutterResult) -> Void)? = nil) {
        let service = AppleCompanionServices(presenter: presenter, player: player)
        retained = service
        let channel = FlutterMethodChannel(name: "zangetsu/apple_companion", binaryMessenger: messenger)
        channel.setMethodCallHandler { [service] call, result in service.handle(call, result) }
        #if os(iOS)
        // Ronde 74: BGTask dispatch needs the channel after register.
        HutatsuBackgroundTasks.channel = channel
        #endif
    }
    /// Keychain lookup for the single saved pairing record (device-only, not synced).
    private var keyQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "zangetsu.companion", kSecAttrAccount as String: "pairing"]
    }
    /// Dispatches Keychain, discovery, scanning and optional activity/player platform operations.
    /// Methods: `remoteSnapshot` (iOS Live Activity), `readStore`/`writeStore` (pairing JSON),
    /// `discover`/`publish`/`unpublish` (Bonjour), `player`/`stream` (tvOS), `scanPairing` (iOS).
    private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
        switch call.method {
        case "remoteSnapshot":
            #if os(iOS)
            if #available(iOS 16.2, *) {
                let state = call.arguments as? [String: Any] ?? [:]
                let active = state["active"] as? Bool == true && state["playerForeground"] as? Bool == true
                Task { @MainActor in
                    let existing = Activity<RemoteActivityAttributes>.activities.first
                    if !active {
                        for activity in Activity<RemoteActivityAttributes>.activities {
                            await activity.end(nil, dismissalPolicy: .immediate)
                        }
                    } else if ActivityAuthorizationInfo().areActivitiesEnabled {
                        let snapshot = RemoteActivityAttributes.ContentState(title: state["title"] as? String ?? "Hutatsu",
                            episode: state["episodeLabel"] as? String ?? "TV remote", playing: state["playing"] as? Bool == true,
                            staleLabel: state["staleLabel"] as? String ?? "Open Hutatsu to reconnect",
                            tvRemoteLabel: state["tvRemoteLabel"] as? String ?? "TV remote")
                        let content = ActivityContent(state: snapshot, staleDate: Date().addingTimeInterval(120))
                        if let existing { await existing.update(content) }
                        else if UIApplication.shared.applicationState == .active {
                            _ = try? Activity.request(attributes: RemoteActivityAttributes(name: "Hutatsu TV remote"), content: content, pushType: nil)
                        }
                    }
                }
            }
            #endif
            result(nil)
        case "localActivity":
            // Ronde 72: local download/playback Live Activity. Local updates
            // only (pushType nil, no APNs); a new activity may only be
            // requested while the app is foreground, per ActivityKit rules.
            // Ends ONLY LocalActivityAttributes activities; the TV-remote
            // activity is a separate type and is never touched here.
            #if os(iOS)
            if #available(iOS 16.2, *) {
                let state = call.arguments as? [String: Any] ?? [:]
                let active = state["active"] as? Bool == true
                Task { @MainActor in
                    if !active {
                        for activity in Activity<LocalActivityAttributes>.activities {
                            await activity.end(nil, dismissalPolicy: .immediate)
                        }
                    } else if ActivityAuthorizationInfo().areActivitiesEnabled {
                        // Clamp at the bridge too: -1 is the indeterminate
                        // sentinel, anything else must land in 0...1 so
                        // the widget percent can never leave 0...100.
                        let rawProgress = (state["progress"] as? NSNumber)?.doubleValue ?? -1
                        let progress = rawProgress.isFinite && rawProgress >= 0
                            ? min(max(rawProgress, 0), 1) : -1.0
                        let snapshot = LocalActivityAttributes.ContentState(
                            kind: state["kind"] as? String ?? "download",
                            title: state["title"] as? String ?? "Hutatsu",
                            subtitle: state["subtitle"] as? String ?? "",
                            progress: progress,
                            playing: state["playing"] as? Bool == true,
                            staleLabel: state["staleLabel"] as? String ?? "Open Hutatsu to refresh")
                        let stale = (state["staleSeconds"] as? NSNumber)?.doubleValue ?? 180
                        let content = ActivityContent(
                            state: snapshot,
                            staleDate: Date().addingTimeInterval(max(30, stale)))
                        let existing = Activity<LocalActivityAttributes>.activities
                        if let first = existing.first {
                            await first.update(content)
                            for extra in existing.dropFirst() {
                                await extra.end(nil, dismissalPolicy: .immediate)
                            }
                        } else if UIApplication.shared.applicationState == .active {
                            _ = try? Activity.request(
                                attributes: LocalActivityAttributes(name: "Hutatsu"),
                                content: content, pushType: nil)
                        }
                    }
                }
            }
            #endif
            result(nil)
        case "spotlightIndex", "spotlightClear", "takePendingIntent":
            // Ronde 73: Spotlight library index + App Intent handoff.
            // iOS only; tvOS/Android answer nil (honest degradation).
            #if os(iOS)
            if call.method == "takePendingIntent" {
                let defaults = UserDefaults.standard
                let pending = defaults.string(forKey: HutatsuPendingIntent.key)
                let storedAt = defaults.double(forKey: HutatsuPendingIntent.dateKey)
                defaults.removeObject(forKey: HutatsuPendingIntent.key)
                defaults.removeObject(forKey: HutatsuPendingIntent.dateKey)
                // A parked link older than ten minutes is stale: the
                // intent that minted it is long past, and opening a
                // title unprompted on a later launch would surprise.
                let fresh = storedAt > 0
                    && Date().timeIntervalSince1970 - storedAt < 600
                result(fresh ? pending.flatMap {
                    HutatsuPendingIntent.isAllowed($0) ? $0 : nil
                } : nil)
            } else if #available(iOS 16.0, *) {
                let items = call.method == "spotlightClear"
                    ? [] : (call.arguments as? [[String: Any]] ?? [])
                HutatsuSpotlight.replaceIndex(with: items)
                result(nil)
            } else {
                // iOS 15: no App Intents; Spotlight index is cleared
                // so an OS downgrade path never leaves stale titles.
                HutatsuSpotlight.clearIndex()
                result(nil)
            }
            #else
            result(nil)
            #endif
        case "handoffPublish", "handoffClear":
            // UX22: Apple Handoff for the Detail page on screen.
            // Dart owns the privacy gate (same rule as Spotlight);
            // native re-validates shape before becoming current.
            // iOS only; tvOS answers nil (no Handoff surface).
            #if os(iOS)
            if call.method == "handoffClear" {
                HutatsuHandoff.clear()
            } else {
                HutatsuHandoff.publish(
                    call.arguments as? [String: Any] ?? [:])
            }
            result(nil)
            #else
            result(nil)
            #endif
        case "widgetSnapshot", "shareGate", "shareInboxTake",
             "shareInboxClear":
            // Ronde 75: App Group widget snapshot + Share Extension
            // inbox. iOS only; tvOS answers nil. Suite nil (App
            // Group not provisioned) answers false/nil — fail-closed,
            // never a standard-defaults fallback.
            #if os(iOS)
            switch call.method {
            case "widgetSnapshot":
                result(HutatsuAppGroup.writeWidgetSnapshot(
                    call.arguments as? [String: Any] ?? [:]))
            case "shareGate":
                result(HutatsuAppGroup.writeShareGate(
                    call.arguments as? [String: Any] ?? [:]))
            case "shareInboxTake":
                result(HutatsuAppGroup.takeShareInbox())
            default:
                result(HutatsuAppGroup.clearShareInbox())
            }
            #else
            result(nil)
            #endif
        case "bgTaskSchedule", "bgTaskTakePending", "bgTaskComplete",
             "bgTaskEnvironment", "bgTaskDisarm":
            // Ronde 74: BGTaskScheduler bridge. iOS only; tvOS
            // answers nil (honest degradation, no such surface).
            #if os(iOS)
            HutatsuBackgroundTasks.handleBridge(call, result)
            #else
            result(nil)
            #endif
        case "readStore":
            var query = keyQuery
            query[kSecReturnData as String] = true
            var data: CFTypeRef?
            let status = SecItemCopyMatching(query as CFDictionary, &data)
            if status == errSecItemNotFound { result(nil) }
            else if status == errSecSuccess, let data = data as? Data { result(String(data: data, encoding: .utf8)) }
            else { result(FlutterError(code: "keychain", message: "Cannot read saved pairing (\(status)).", details: nil)) }
        case "writeStore":
            guard let value = call.arguments as? String, let data = value.data(using: .utf8) else {
                result(FlutterError(code: "arguments", message: "Pairing data required", details: nil)); return
            }
            let values: [String: Any] = [kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            var status = SecItemUpdate(keyQuery as CFDictionary, values as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(keyQuery.merging(values) { _, new in new } as CFDictionary, nil)
            }
            result(status == errSecSuccess ? nil : FlutterError(code: "keychain", message: "Cannot save pairing (\(status)).", details: nil))
        case "discover":
            guard discoveryResult == nil else { result(FlutterError(code: "busy", message: "Already looking for TVs", details: nil)); return }
            discoveryResult = result; found = []; services = []
            browser = NetServiceBrowser(); browser?.delegate = self
            browser?.searchForServices(ofType: "_zangetsu-remote._tcp.", inDomain: "local.")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.finishDiscovery() }
        case "publish":
            guard let args = call.arguments as? [String: Any], let port = args["port"] as? Int else {
                result(FlutterError(code: "arguments", message: "Port required", details: nil)); return
            }
            published?.stop()
            let service = NetService(domain: "local.", type: "_zangetsu-remote._tcp.", name: "Hutatsu Apple TV", port: Int32(port))
            if let id = args["deviceId"] as? String { service.setTXTRecord(NetService.data(fromTXTRecord: ["deviceId": Data(id.utf8)])) }
            published = service; service.publish(); result(nil)
        case "unpublish": published?.stop(); published = nil; result(nil)
        case "player", "stream":
            guard let player else { result(FlutterError(code: "unsupported", message: "Receiver mode requires Apple TV", details: nil)); return }
            player(call.method, call.arguments as? [String: Any] ?? [:], result)
        case "scanPairing":
            #if os(iOS)
            AVCaptureDevice.requestAccess(for: .video) { [weak self] allowed in
                DispatchQueue.main.async {
                    guard allowed else { result(FlutterError(code: "camera", message: "Allow camera access in Settings to scan the TV QR.", details: nil)); return }
                    let vc = self?.presenter ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController
                    guard var host = vc else { result(FlutterError(code: "camera", message: "Open Hutatsu to scan", details: nil)); return }
                    while let next = host.presentedViewController { host = next }
                    host.present(CompanionQRScanner(result: result), animated: true)
                }
            }
            #else
            result(FlutterError(code: "unsupported", message: "Scan the TV using your phone", details: nil))
            #endif
        default: result(FlutterMethodNotImplemented)
        }
    }
    /// Completes a bounded discovery request once and releases browser resources.
    private func finishDiscovery() {
        browser?.stop(); browser = nil
        services.forEach { $0.stop() }; services = []
        let done = discoveryResult; discoveryResult = nil; done?(found)
    }
    /// Keeps each found TV service and starts resolving its address.
    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        services.append(service); service.delegate = self; service.resolve(withTimeout: 2.5)
    }
    /// Ends discovery when Bonjour cannot search, surfacing a Local Network permission error.
    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        // -72008 (NoAuth) means Local Network access was denied; report it instead of an empty list.
        let code = errorDict[NetService.errorCode]?.intValue ?? 0
        guard code == -72008, let done = discoveryResult else { finishDiscovery(); return }
        discoveryResult = nil
        browser.stop(); self.browser = nil
        services.forEach { $0.stop() }; services = []
        done(FlutterError(code: "localNetwork", message: "Allow Local Network for Hutatsu in iPhone Settings > Privacy & Security > Local Network, then try again.", details: nil))
    }
    /// Extracts reachable IPv4 endpoints and advertised receiver identity from Bonjour.
    func netServiceDidResolveAddress(_ sender: NetService) {
        guard discoveryResult != nil else { return }
        // The TXT deviceId lets the phone refresh a saved TV whose IP changed.
        let deviceId = sender.txtRecordData().flatMap { NetService.dictionary(fromTXTRecord: $0)["deviceId"] }.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        for address in sender.addresses ?? [] {
            let host: String? = address.withUnsafeBytes { raw in
                guard let base = raw.baseAddress, raw.count >= MemoryLayout<sockaddr_in>.size else { return nil }
                let sa = base.assumingMemoryBound(to: sockaddr.self)
                guard sa.pointee.sa_family == UInt8(AF_INET) else { return nil }
                var ip = base.assumingMemoryBound(to: sockaddr_in.self).pointee.sin_addr
                var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                guard inet_ntop(AF_INET, &ip, &text, socklen_t(INET_ADDRSTRLEN)) != nil else { return nil }
                return String(cString: text)
            }
            if let host, !found.contains(where: { $0["address"] == "\(host):\(sender.port)" }) {
                found.append(["name": sender.name, "address": "\(host):\(sender.port)", "deviceId": deviceId])
            }
        }
    }
}

#if os(iOS)
/// Owns camera lifetime and returns at most one validated companion QR result.
private final class CompanionQRScanner: UIViewController, AVCaptureMetadataOutputObjectsDelegate, UIAdaptivePresentationControllerDelegate {
    private let session = AVCaptureSession()
    /// Serial queue for blocking capture-session setup and start/stop calls.
    private let queue = DispatchQueue(label: "hutatsu.qr.camera")
    /// Pending `scanPairing` result; cleared once answered so it fires only once.
    private var result: FlutterResult?
    private var preview: AVCaptureVideoPreviewLayer?
    /// Creates a scanner that answers `result` with the QR text, nil on cancel, or an error.
    init(result: @escaping FlutterResult) { self.result = result; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    /// Adds the Cancel button and configures the camera off the main thread.
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = .black
        presentationController?.delegate = self
        let cancel = UIButton(type: .system)
        cancel.setTitle("Cancel", for: .normal); cancel.addTarget(self, action: #selector(cancelScan), for: .touchUpInside)
        cancel.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(cancel)
        NSLayoutConstraint.activate([cancel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12), cancel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)])
        queue.async { [weak self] in
            guard let self, let camera = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: camera), self.session.canAddInput(input) else {
                DispatchQueue.main.async { self?.finish(FlutterError(code: "camera", message: "Camera unavailable", details: nil)) }; return
            }
            self.session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard self.session.canAddOutput(output) else { DispatchQueue.main.async { self.finish(nil) }; return }
            self.session.addOutput(output); output.setMetadataObjectsDelegate(self, queue: .main); output.metadataObjectTypes = [.qr]
            DispatchQueue.main.async {
                let layer = AVCaptureVideoPreviewLayer(session: self.session)
                layer.videoGravity = .resizeAspectFill; layer.frame = self.view.bounds
                self.view.layer.insertSublayer(layer, at: 0); self.preview = layer
            }
            self.session.startRunning()
        }
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); preview?.frame = view.bounds }
    /// Stops the camera whenever the scanner leaves the screen.
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); queue.async { [session] in session.stopRunning() } }
    /// Cancel button: closes the scanner without a code.
    @objc private func cancelScan() { finish(nil) }
    /// Dismisses scanning and clears the callback before delivering the result.
    private func finish(_ value: Any?) { guard let done = result else { return }; result = nil; dismiss(animated: true); done(value) }
    /// Answers nil when the user swipes the sheet away instead of tapping Cancel.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { let done = result; result = nil; done?(nil) }
    /// Accepts only the companion remote QR scheme; unrelated codes leave scanning active.
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let raw = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue,
              let url = URL(string: raw), url.scheme == "zangetsu-remote", url.host == "remote" else { return }
        finish(raw)
    }
}
#endif

#if os(iOS)
// MARK: - Ronde 73: App Intents (Siri/Shortcuts) + Spotlight

/// Handoff slot between an App Intent / Spotlight tap (which may
/// cold-start the app before Dart exists) and Dart, which takes the
/// link on init and on every resume. Only the three link shapes
/// this app mints are allowed back out; anything else that somehow
/// lands in defaults is dropped, never routed.
enum HutatsuPendingIntent {
    static let key = "hutatsu.pendingIntentURL"
    static let dateKey = "hutatsu.pendingIntentDate"

    static func store(_ url: String) {
        guard isAllowed(url) else { return }
        UserDefaults.standard.set(url, forKey: key)
        UserDefaults.standard.set(
            Date().timeIntervalSince1970, forKey: dateKey)
    }

    static func isAllowed(_ url: String) -> Bool {
        url == "hutatsu://continue"
            || url.hasPrefix("hutatsu://search")
            || url.hasPrefix("hutatsu://open?")
    }
}

/// Spotlight index for the active profile's library. Dart owns the
/// privacy gate (Kids/NSFW/incognito/profile); this side re-checks
/// the shape anyway — identifier must be a hutatsu://open link,
/// titles are length-capped and stripped of control characters,
/// and the item count is capped — so a Dart bug cannot turn the
/// system index into an arbitrary-title billboard. Replacing is
/// delete-domain-then-index, so items from a previous profile can
/// never survive a rebuild.
/// Apple Handoff (UX22): the Detail title being browsed, offered
/// on the viewer's other Apple device. Dart privacy-gates before
/// sending (adult/Kids/incognito/identity/opt-out, the Spotlight
/// rule); this side re-checks anyway — activity type allowlist,
/// deep link must be a hutatsu://open link, title capped and
/// stripped — so a Dart bug cannot put an arbitrary title on
/// another device's Lock Screen. eligibleForSearch stays false:
/// Spotlight indexing is the separate, library-wide surface.
/// Receiving parks the link in HutatsuPendingIntent (SceneDelegate),
/// so Dart re-gates under the receiving profile before opening.
enum HutatsuHandoff {
    static let activityType = "com.hutatsu.app.open-item"
    static let deepLinkKey = "hutatsu.deepLink"
    private static var current: NSUserActivity?

    static func publish(_ raw: [String: Any]) {
        guard raw["activityType"] as? String == activityType,
              let deepLink = raw["deepLink"] as? String,
              deepLink.hasPrefix("hutatsu://open?"),
              deepLink.count <= 2048,
              let rawTitle = raw["title"] as? String else {
            clear()
            return
        }
        let title = rawTitle.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) }
        let cleanTitle = String(
            String.UnicodeScalarView(title).prefix(200))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { clear(); return }
        if let existing = current,
           existing.userInfo?[deepLinkKey] as? String == deepLink,
           existing.title == cleanTitle {
            existing.becomeCurrent()
            return
        }
        current?.invalidate()
        let activity = NSUserActivity(activityType: activityType)
        activity.title = cleanTitle
        activity.userInfo = [deepLinkKey: deepLink]
        activity.requiredUserInfoKeys = [deepLinkKey]
        activity.isEligibleForHandoff = true
        activity.isEligibleForSearch = false
        activity.isEligibleForPublicIndexing = false
        current = activity
        activity.becomeCurrent()
    }

    static func clear() {
        current?.resignCurrent()
        current?.invalidate()
        current = nil
    }
}

enum HutatsuSpotlight {
    static let domain = "hutatsu.library"
    static let maxItems = 200

    static func clearIndex() {
        CSSearchableIndex.default().deleteSearchableItems(
            withDomainIdentifiers: [domain]) { _ in }
    }

    @available(iOS 16.0, *)
    static func replaceIndex(with rawItems: [[String: Any]]) {
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: [domain]) { _ in
            let items: [CSSearchableItem] = rawItems.prefix(maxItems).compactMap { raw in
                guard let id = raw["id"] as? String,
                      id.hasPrefix("hutatsu://open?"),
                      let rawTitle = raw["title"] as? String else { return nil }
                let title = clean(rawTitle, cap: 200)
                guard !title.isEmpty else { return nil }
                let attributes = CSSearchableItemAttributeSet(
                    contentType: UTType.item)
                attributes.title = title
                if let description = raw["description"] as? String {
                    attributes.contentDescription = clean(description, cap: 200)
                }
                if let keywords = raw["keywords"] as? [String] {
                    attributes.keywords = keywords.prefix(12)
                        .map { clean($0, cap: 80) }.filter { !$0.isEmpty }
                }
                return CSSearchableItem(
                    uniqueIdentifier: id,
                    domainIdentifier: domain,
                    attributeSet: attributes)
            }
            guard !items.isEmpty else { return }
            index.indexSearchableItems(items) { _ in }
        }
    }

    private static func clean(_ value: String, cap: Int) -> String {
        let stripped = value.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) }
        return String(String.UnicodeScalarView(stripped).prefix(cap))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// "Continue watching" via Siri/Shortcuts. Carries no title
/// identity: Dart resolves the most recent unfinished entry from
/// local history under the current profile's gates, so the intent
/// cannot be aimed at a specific (or someone else's) title.
@available(iOS 16.0, *)
struct ContinueWatchingIntent: AppIntent {
    static var title: LocalizedStringResource = "Continue watching"
    static var description = IntentDescription(
        "Open Hutatsu at the title you were watching.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        HutatsuPendingIntent.store("hutatsu://continue")
        return .result()
    }
}

/// "Search titles" via Siri/Shortcuts, with an optional query
/// parameter for Shortcuts automations. The query is encoded as a
/// URL query item here and sanitized again in Dart.
@available(iOS 16.0, *)
struct SearchTitlesIntent: AppIntent {
    static var title: LocalizedStringResource = "Search titles"
    static var description = IntentDescription(
        "Open Hutatsu search, optionally with a title to look for.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Title")
    var query: String?

    func perform() async throws -> some IntentResult {
        var components = URLComponents()
        components.scheme = "hutatsu"
        components.host = "search"
        if let query, !query.isEmpty {
            components.queryItems = [URLQueryItem(name: "q", value: query)]
        }
        if let url = components.url?.absoluteString {
            HutatsuPendingIntent.store(url)
        }
        return .result()
    }
}

/// Siri phrases for the two intents. English phrases in v1; the
/// intent titles follow the same strings. Localized phrases need
/// Localizable.strings in the Runner target — a known caveat, not
/// silently claimed.
@available(iOS 16.0, *)
struct HutatsuShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ContinueWatchingIntent(),
            phrases: [
                "Continue watching in \(.applicationName)",
                "Resume watching in \(.applicationName)",
            ],
            shortTitle: "Continue watching",
            systemImageName: "play.circle")
        AppShortcut(
            intent: SearchTitlesIntent(),
            phrases: [
                "Search titles in \(.applicationName)",
                "Search in \(.applicationName)",
            ],
            shortTitle: "Search titles",
            systemImageName: "magnifyingglass")
    }
}
#endif


#if os(iOS)
// MARK: - Ronde 74: BGTaskScheduler (refresh + processing)

/// Native half of the honest iOS background work. Registration
/// must happen before the app finishes launching (AppDelegate
/// calls `register()` first); the identifiers must also be listed
/// in Info.plist `BGTaskSchedulerPermittedIdentifiers`, and the
/// `fetch` + `processing` background modes must be declared, or
/// the system refuses the submissions.
///
/// Scheduling honesty: `earliestBeginDate` is a floor, not a
/// promise. iOS may run these hours late or not at all (Low
/// Power Mode, Background App Refresh off, force-quit, an app
/// the user rarely opens). Dart states that in the settings UI;
/// nothing here pretends otherwise.
///
/// Handoff: a task that cold-launches the app arrives before
/// Dart exists, so it is parked until Dart calls
/// `bgTaskTakePending` (only once profile identity is loaded —
/// taking it earlier would discard it into the identity hold)
/// and later `bgTaskComplete` with the per-task token it was
/// handed. Dart drains BOTH kinds, so a refresh and a
/// processing task parked together both run. A task that wakes
/// a suspended process after Dart armed pickup (first
/// `bgTaskTakePending`) is dispatched straight over the channel
/// as `bgTaskRun` and completed with Dart's bool. Completion is
/// per task INSTANCE: expiration, dispatch replies, and Dart
/// completions all carry the exact task/token, so none can
/// complete a different (newer) task of the same kind. The
/// expiration handler always wins for its own task.
enum HutatsuBackgroundTasks {
    static let refreshIdentifier = "com.hutatsu.app.refresh"
    static let processingIdentifier = "com.hutatsu.app.processing"

    /// Channel retained at bridge registration for dispatch.
    static var channel: FlutterMethodChannel?
    /// Dart has armed pickup (identity loaded, first
    /// bgTaskTakePending). Before that, tasks only park: a
    /// schedule sync alone must not dispatch work into an
    /// unloaded identity.
    private static var pickupArmed = false
    /// Last schedule verdict Dart proved (nil = never proved).
    /// A delivered task resubmits its successor ONLY when
    /// this is true: the old unconditional resubmit kept the
    /// chain alive forever after opt-out / Kids / incognito
    /// cancelled it, because every delivered task scheduled
    /// the next one (fix2 F6). Persisted (fix3 LOW): on a
    /// cold BG launch this process has no in-memory verdict
    /// yet, and identity may not load before the window ends
    /// (boot gate) — without the persisted verdict the
    /// successor was never submitted and the chain died
    /// until the next foreground launch. Opt-out persists
    /// false, so a cold delivery still cannot resurrect it.
    private static var scheduleEnabled: Bool? =
        UserDefaults.standard.object(
            forKey: "hutatsu.bgTask.scheduleEnabled") as? Bool
    /// Parked system tasks by kind ("refresh"/"processing"),
    /// each with the token Dart must echo to complete it.
    private static var pending: [String: (task: BGTask, token: String)] = [:]
    /// Tokens already handed to Dart (invoke or takePending), so
    /// a task is never run twice through both paths.
    private static var dispatched: Set<String> = []

    /// Register both handlers. Call before launch finishes.
    static func register() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: refreshIdentifier, using: nil
        ) { task in handle(task, kind: "refresh") }
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: processingIdentifier, using: nil
        ) { task in handle(task, kind: "processing") }
    }

    private static func handle(_ task: BGTask, kind: String) {
        // Schedule the next window first — but only when Dart
        // last proved the schedule enabled. A task delivered
        // after opt-out must not resurrect the chain.
        if scheduleEnabled == true {
            submitIfNeeded(kind: kind)
        }
        let token = UUID().uuidString
        task.expirationHandler = {
            DispatchQueue.main.async {
                complete(kind: kind, token: token, success: false)
            }
        }
        DispatchQueue.main.async {
            // A duplicate delivery replaces the parked task; the
            // replaced one is completed so it cannot leak, and
            // its token can no longer complete anything.
            if let replaced = pending[kind] {
                dispatched.remove(replaced.token)
                replaced.task.setTaskCompleted(success: false)
            }
            pending[kind] = (task: task, token: token)
            dispatchIfReady(kind: kind)
        }
    }

    private static func dispatchIfReady(kind: String) {
        guard pickupArmed, let channel, let entry = pending[kind],
              !dispatched.contains(entry.token) else { return }
        dispatched.insert(entry.token)
        let token = entry.token
        channel.invokeMethod(
            "bgTaskRun", arguments: ["kind": kind, "token": token]
        ) { reply in
            // Dart dispatched into an unloaded identity (disarm
            // raced delivery): keep the task parked for the
            // next identity instead of consuming it, and stay
            // disarmed until pickup re-arms.
            if (reply as? String) == "deferred" {
                dispatched.remove(token)
                pickupArmed = false
                return
            }
            complete(
                kind: kind, token: token,
                success: reply as? Bool ?? false)
        }
    }

    /// Complete only the exact task instance [token] was issued
    /// for. A stale completion (expired, replaced, or already
    /// completed) is discarded, never applied to a newer task.
    private static func complete(kind: String, token: String, success: Bool) {
        guard let entry = pending[kind], entry.token == token else { return }
        pending.removeValue(forKey: kind)
        dispatched.remove(token)
        entry.task.setTaskCompleted(success: success)
    }

    /// Submit only when no request for this kind is already
    /// pending: resubmitting on every schedule sync reset
    /// `earliestBeginDate` each time (profile/context/incognito
    /// syncs pushed the window out indefinitely) and submitted
    /// without checking anything (fix2 F6).
    private static func submitIfNeeded(kind: String) {
        let identifier = kind == "refresh"
            ? refreshIdentifier : processingIdentifier
        BGTaskScheduler.shared.getPendingTaskRequests { requests in
            DispatchQueue.main.async {
                if requests.contains(where: {
                    $0.identifier == identifier
                }) {
                    return
                }
                submit(kind: kind)
            }
        }
    }

    /// Submit (or cancel) both tasks to match Dart's opt-in.
    /// Wi-Fi-only cannot be expressed to BGTaskScheduler; Dart
    /// enforces it at run time from the environment facts.
    private static func submit(kind: String) {
        do {
            if kind == "refresh" {
                let request = BGAppRefreshTaskRequest(
                    identifier: refreshIdentifier)
                request.earliestBeginDate =
                    Date(timeIntervalSinceNow: 4 * 60 * 60)
                try BGTaskScheduler.shared.submit(request)
            } else {
                let request = BGProcessingTaskRequest(
                    identifier: processingIdentifier)
                request.earliestBeginDate =
                    Date(timeIntervalSinceNow: 60 * 60)
                request.requiresNetworkConnectivity = true
                // Not external-power-only: an unplugged phone on
                // Wi-Fi with a healthy battery may still work;
                // Dart's battery gate declines below its floor.
                request.requiresExternalPower = false
                try BGTaskScheduler.shared.submit(request)
            }
        } catch {
            // Already scheduled, Background App Refresh off, or
            // the system refused: scheduling is best-effort and
            // the UI never promised a time.
        }
    }

    static func handleBridge(
        _ call: FlutterMethodCall, _ result: @escaping FlutterResult
    ) {
        switch call.method {
        case "bgTaskSchedule":
            // A schedule sync does NOT arm dispatch: identity may
            // not be loaded yet, and dispatching now would discard
            // the parked task into the identity hold.
            let args = call.arguments as? [String: Any] ?? [:]
            if args["enabled"] as? Bool == true {
                scheduleEnabled = true
                UserDefaults.standard.set(
                    true, forKey: "hutatsu.bgTask.scheduleEnabled")
                submitIfNeeded(kind: "refresh")
                submitIfNeeded(kind: "processing")
            } else {
                // Opt-out / Kids / incognito: cancel pending
                // requests, stop resubmitting successors, and
                // disarm dispatch so a parked task is not
                // delivered into this identity.
                scheduleEnabled = false
                UserDefaults.standard.set(
                    false, forKey: "hutatsu.bgTask.scheduleEnabled")
                pickupArmed = false
                BGTaskScheduler.shared.cancel(
                    taskRequestWithIdentifier: refreshIdentifier)
                BGTaskScheduler.shared.cancel(
                    taskRequestWithIdentifier: processingIdentifier)
            }
            result(nil)
        case "bgTaskDisarm":
            // Identity transition: dispatch stays parked until
            // Dart re-arms via bgTaskTakePending under the
            // loaded identity. The armed latch must not survive
            // a profile switch / logout (fix2 F6).
            pickupArmed = false
            result(nil)
        case "bgTaskTakePending":
            // Dart calls this only once identity is loaded, and
            // drains it until nil — both kinds get picked up.
            pickupArmed = true
            for kind in ["refresh", "processing"] {
                guard let entry = pending[kind],
                      !dispatched.contains(entry.token) else { continue }
                dispatched.insert(entry.token)
                result(["kind": kind, "token": entry.token])
                return
            }
            result(nil)
        case "bgTaskComplete":
            let args = call.arguments as? [String: Any] ?? [:]
            if let kind = args["kind"] as? String,
               let token = args["token"] as? String {
                complete(
                    kind: kind, token: token,
                    success: args["success"] as? Bool ?? false)
            }
            result(nil)
        case "bgTaskEnvironment":
            environment(result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    /// Battery / Low Power / network facts for Dart's gates.
    /// Network comes from a one-shot NWPathMonitor: expensive
    /// means cellular-class, which is how Wi-Fi-only is told
    /// apart without any private API. Unknown stays unknown
    /// (absent keys) so Dart can fail closed.
    private static func environment(_ result: @escaping FlutterResult) {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        var facts: [String: Any] = [
            "charging": device.batteryState == .charging
                || device.batteryState == .full,
            "lowPowerMode": ProcessInfo.processInfo.isLowPowerModeEnabled,
        ]
        if device.batteryLevel >= 0 {
            facts["batteryLevel"] = Double(device.batteryLevel)
        }
        let monitor = NWPathMonitor()
        var answered = false
        let answer: ([String: Any]) -> Void = { value in
            DispatchQueue.main.async {
                guard !answered else { return }
                answered = true
                monitor.cancel()
                result(value)
            }
        }
        monitor.pathUpdateHandler = { path in
            var value = facts
            value["networkSatisfied"] = path.status == .satisfied
            value["networkExpensive"] = path.isExpensive
            answer(value)
        }
        monitor.start(queue: DispatchQueue.global(qos: .utility))
        DispatchQueue.global(qos: .utility)
            .asyncAfter(deadline: .now() + 2) { answer(facts) }
    }
}
#endif

#if os(iOS)
// MARK: - Ronde 75: App Group widget snapshot + Share Extension inbox

/// Shared App Group between Runner, the RemoteActivity appex
/// (continue widget) and the ShareExtension. Fail-closed: when
/// the suite is nil (entitlement/provisioning not yet granted by
/// the owner's team) every operation reports failure and NOTHING
/// falls back to standard defaults — a widget/inbox that cannot
/// be shared must not silently become a private copy Dart thinks
/// the extension can see.
enum HutatsuAppGroup {
    static let identifier = "group.com.hutatsu.app"
    static let widgetSnapshotKey = "hutatsu.widget.snapshot"
    static let widgetSignatureKey = "hutatsu.widget.signature"
    static let widgetReloadKey = "hutatsu.widget.lastReload"
    static let shareInboxKey = "hutatsu.share.inbox"
    static let shareAcceptModeKey = "hutatsu.share.acceptMode"
    static let shareGateDateKey = "hutatsu.share.gateUpdatedAt"
    static let coverFile = "widget_cover.jpg"

    /// Fix M1: a suite object alone proves nothing —
    /// UserDefaults(suiteName:) can answer non-nil while the
    /// App Group container is unavailable (entitlement /
    /// provisioning missing), and writes then land in a private
    /// copy the extension/widget never sees while Dart believes
    /// they shared. Every operation gates on the container URL
    /// existing; nil container = fail-closed false/nil.
    static var containerURL: URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: identifier)
    }

    static var defaults: UserDefaults? {
        guard containerURL != nil else { return nil }
        return UserDefaults(suiteName: identifier)
    }

    static func clean(_ value: String, cap: Int) -> String {
        let stripped = value.unicodeScalars
            .filter { !CharacterSet.controlCharacters.contains($0) }
        return String(String.UnicodeScalarView(stripped).prefix(cap))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// FNV-1a over the cover bytes (fix M6): the old stamp was
    /// the byte count alone, so a different cover of the same
    /// size kept the old signature and never reloaded.
    static func coverStamp(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return "\(data.count)-\(String(hash, radix: 16))"
    }

    /// Removes the cover file if present. False only when a
    /// file exists and removal actually failed (fix M6: the
    /// caller must hear about it, not `try?` silence).
    private static func removeCover(at coverURL: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: coverURL.path) else {
            return true
        }
        do {
            try FileManager.default.removeItem(at: coverURL)
            return true
        } catch {
            return false
        }
    }

    /// Writes the Dart-gated widget snapshot. Native re-validates
    /// anyway (kind allowlist, caps, cover only when titled and
    /// downscaled/capped here) so a Dart bug cannot put an
    /// arbitrary title or a multi-megabyte image on the Home
    /// Screen. Reload is signature-throttled with a trailing
    /// reload (fix H1): identical snapshots never reload,
    /// ordinary changes reload at most once a minute but always
    /// eventually, and a downgrade from titled to generic/empty
    /// (or a clear, or Dart's forceReload) reloads immediately
    /// so a revoked title never lingers. Cover write/delete
    /// failures answer false (fix M6) so Dart forgets its
    /// signature and retries instead of believing a stale cover
    /// is the new one, or gone.
    static func writeWidgetSnapshot(_ raw: [String: Any]) -> Bool {
        guard let defaults, let container = containerURL else {
            return false
        }
        let kind = raw["kind"] as? String ?? ""
        guard ["clear", "empty", "generic", "titled"].contains(kind) else {
            return false
        }
        let coverURL = container.appendingPathComponent(coverFile)
        let previousKind = (defaults.dictionary(
            forKey: widgetSnapshotKey)?["kind"] as? String) ?? ""
        let downgrade = previousKind == "titled" && kind != "titled"
        let force = downgrade || (raw["forceReload"] as? Bool ?? false)
        if kind == "clear" {
            defaults.removeObject(forKey: widgetSnapshotKey)
            defaults.removeObject(forKey: widgetSignatureKey)
            defaults.synchronize()
            reloadWidget(defaults: defaults, force: true)
            // Snapshot is cleared first (privacy); a cover that
            // could not be deleted still answers false so Dart
            // retries the clear (M6).
            return removeCover(at: coverURL)
        }
        let title = clean(raw["title"] as? String ?? "", cap: 120)
        guard !title.isEmpty else { return false }
        let sub = clean(raw["sub"] as? String ?? "", cap: 120)
        let rawProgress = (raw["progress"] as? NSNumber)?.intValue ?? 0
        let progress = min(max(rawProgress, 0), 100)
        // Cover: titled only, base64 from Dart (it fetched with the
        // source headers), downscaled to <=320px and JPEG-capped
        // here. Any other kind deletes a previous cover file.
        var coverStamp = ""
        var coverOK = true
        if kind == "titled",
           let base64 = raw["coverBase64"] as? String,
           base64.count <= 2_000_000,
           let data = Data(base64Encoded: base64),
           let image = UIImage(data: data),
           let jpeg = downscaledJPEG(image) {
            do {
                try jpeg.write(to: coverURL, options: .atomic)
                coverStamp = Self.coverStamp(jpeg)
            } catch {
                // Write failed: the file on disk is still the
                // PREVIOUS cover. Remove it so the widget cannot
                // pair the new title with the old art, and answer
                // false either way (M6).
                coverOK = false
                _ = removeCover(at: coverURL)
            }
        } else {
            coverOK = removeCover(at: coverURL)
        }
        let signature = [kind, title, sub, "\(progress)", coverStamp]
            .joined(separator: "|")
        defaults.set(
            ["kind": kind, "title": title, "sub": sub,
             "progress": progress],
            forKey: widgetSnapshotKey)
        if defaults.string(forKey: widgetSignatureKey) != signature {
            defaults.set(signature, forKey: widgetSignatureKey)
            defaults.synchronize()
            reloadWidget(defaults: defaults, force: force)
        } else {
            defaults.synchronize()
            if force {
                reloadWidget(defaults: defaults, force: true)
            }
        }
        return coverOK
    }

    /// Pending trailing reload, coalesced: at most one is ever
    /// scheduled, for the moment the throttle window opens.
    private static var trailingReload: DispatchWorkItem?

    private static func reloadWidget(defaults: UserDefaults, force: Bool) {
        let now = Date().timeIntervalSince1970
        let last = defaults.double(forKey: widgetReloadKey)
        if force || now - last >= 60 {
            trailingReload?.cancel()
            trailingReload = nil
            defaults.set(now, forKey: widgetReloadKey)
            defaults.synchronize()
            WidgetCenter.shared.reloadTimelines(ofKind: "HutatsuContinueWidget")
            return
        }
        // Fix H1 trailing: a throttled change is not dropped —
        // schedule one reload for when the window opens so the
        // final snapshot always reaches the widget.
        trailingReload?.cancel()
        let work = DispatchWorkItem {
            trailingReload = nil
            let firedAt = Date().timeIntervalSince1970
            defaults.set(firedAt, forKey: widgetReloadKey)
            defaults.synchronize()
            WidgetCenter.shared.reloadTimelines(ofKind: "HutatsuContinueWidget")
        }
        trailingReload = work
        DispatchQueue.main.asyncAfter(
            deadline: .now() + max(0.1, 60 - (now - last)), execute: work)
    }

    /// <=320px on the long edge, JPEG quality stepped down until
    /// <=200 KB; nil when even that fails (widget shows generic
    /// art instead of a huge file in the shared container).
    private static func downscaledJPEG(_ image: UIImage) -> Data? {
        let maxEdge: CGFloat = 320
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxEdge / max(size.width, size.height))
        let target = CGSize(width: max(1, size.width * scale),
                            height: max(1, size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        for quality in [0.7, 0.5, 0.35] {
            if let data = resized.jpegData(compressionQuality: quality),
               data.count <= 200_000 {
                return data
            }
        }
        return nil
    }

    /// Snapshots the share acceptMode for the extension UI, with
    /// the write time the extension expiry reads (fix M5).
    /// Unknown values degrade to searchOnly (saving fails closed).
    static func writeShareGate(_ raw: [String: Any]) -> Bool {
        guard let defaults else { return false }
        let mode = raw["acceptMode"] as? String ?? ""
        let safe = ["full", "searchOnly", "none"].contains(mode)
            ? mode : "searchOnly"
        defaults.set(safe, forKey: shareAcceptModeKey)
        defaults.set(Date().timeIntervalSince1970, forKey: shareGateDateKey)
        defaults.synchronize()
        return true
    }

    /// Atomically takes the share inbox (read + clear) and
    /// re-validates every payload: caps, action allowlist, count.
    /// Nil container/suite = nil result (Dart defers, nothing is
    /// invented).
    static func takeShareInbox() -> [[String: Any]]? {
        guard let defaults else { return nil }
        let raw = defaults.array(forKey: shareInboxKey) ?? []
        defaults.removeObject(forKey: shareInboxKey)
        defaults.synchronize()
        var seen = Set<String>()
        var out: [[String: Any]] = []
        for entry in raw {
            guard let item = entry as? [String: Any],
                  let id = item["id"] as? String,
                  !id.isEmpty, id.count <= 64,
                  let value = item["value"] as? String,
                  !value.trimmingCharacters(
                      in: .whitespacesAndNewlines).isEmpty,
                  value.count <= 2048,
                  let action = item["action"] as? String,
                  action == "search" || action == "save",
                  seen.insert("\(action)|\(value)").inserted else {
                continue
            }
            out.append([
                "id": id, "value": value, "action": action,
                "createdAtMs": (item["createdAtMs"] as? NSNumber)?
                    .intValue ?? 0,
            ])
            if out.count >= 20 { break }
        }
        return out
    }

    static func clearShareInbox() -> Bool {
        guard let defaults else { return false }
        defaults.removeObject(forKey: shareInboxKey)
        defaults.synchronize()
        return true
    }
}
#endif
