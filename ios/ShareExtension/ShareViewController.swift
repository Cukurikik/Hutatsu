import UIKit
import UniformTypeIdentifiers

/// Share Extension (ronde 75): receives ONE web URL or a piece of
/// text from the iOS share sheet and hands it to the app through
/// the App Group inbox — payload only, capped and deduped, then
/// the bare `hutatsu://share` link (no query, so the link itself
/// can name nothing). The URL is never fetched here or in Dart.
///
/// The acceptMode snapshot Dart writes into the App Group decides
/// what this UI may offer: `none` (Kids profile / opted out)
/// refuses everything, `searchOnly` (incognito / identity unknown
/// / missing snapshot) disables Save so saving fails closed, and
/// only `full` offers both. Dart re-checks the live gate at
/// pickup regardless — this snapshot is early refusal, not trust.
final class ShareViewController: UIViewController {
    private static let appGroup = "group.com.hutatsu.app"
    private static let inboxKey = "hutatsu.share.inbox"
    private static let acceptModeKey = "hutatsu.share.acceptMode"
    private static let maxInboxItems = 20
    private static let maxUrlLength = 2048
    private static let maxTextLength = 500
    private static let acceptModeKeyDate = "hutatsu.share.gateUpdatedAt"
    /// Fix M5: a `full` snapshot older than this is not trusted
    /// (mirrors Dart shareAcceptModeMaxAge).
    private static let acceptModeMaxAge: TimeInterval = 24 * 60 * 60

    private var sharedValue: String?
    private var isUrl = false
    /// Fix M4: the attachment loads asynchronously; buttons stay
    /// disabled until it lands, so an early tap cannot refuse
    /// (and permanently disable) a share that is still loading.
    private var loaded = false
    private var submitted = false
    private let titleLabel = UILabel()
    private let previewLabel = UILabel()
    private let noteLabel = UILabel()
    private let searchButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)

    private var acceptMode: String {
        // Fix M1: no App Group container = nothing is shared;
        // refuse rather than write into a private suite copy.
        guard FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: Self.appGroup) != nil,
              let defaults = UserDefaults(suiteName: Self.appGroup) else {
            return "none"
        }
        let mode = defaults.string(forKey: Self.acceptModeKey) ?? ""
        let known = ["full", "searchOnly", "none"].contains(mode)
            ? mode : "searchOnly"
        // Fix M5: an expired/missing/future-dated `full` degrades
        // to searchOnly — the profile behind a stale snapshot may
        // no longer be active, so saving fails closed again.
        // `none`/`searchOnly` never upgrade with age.
        if known == "full" {
            let writtenAt = defaults.double(forKey: Self.acceptModeKeyDate)
            let age = Date().timeIntervalSince1970 - writtenAt
            if writtenAt <= 0 || age < 0 || age > Self.acceptModeMaxAge {
                return "searchOnly"
            }
        }
        return known
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        buildUI()
        extractSharedItem()
    }

    private func buildUI() {
        titleLabel.text = NSLocalizedString(
            "share.title", comment: "Share to Hutatsu")
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        previewLabel.font = .preferredFont(forTextStyle: .subheadline)
        previewLabel.textColor = .secondaryLabel
        previewLabel.numberOfLines = 3
        noteLabel.font = .preferredFont(forTextStyle: .footnote)
        noteLabel.textColor = .secondaryLabel
        noteLabel.numberOfLines = 0

        searchButton.setTitle(
            NSLocalizedString("share.search", comment: "Search"),
            for: .normal)
        saveButton.setTitle(
            NSLocalizedString("share.save", comment: "Save"),
            for: .normal)
        cancelButton.setTitle(
            NSLocalizedString("share.cancel", comment: "Cancel"),
            for: .normal)
        searchButton.addTarget(
            self, action: #selector(searchTapped), for: .touchUpInside)
        saveButton.addTarget(
            self, action: #selector(saveTapped), for: .touchUpInside)
        cancelButton.addTarget(
            self, action: #selector(cancelTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [
            titleLabel, previewLabel, noteLabel,
            searchButton, saveButton, cancelButton,
        ])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(
                equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
        ])
        applyAcceptMode()
    }

    private func applyAcceptMode() {
        // Buttons arm only once the attachment has loaded and
        // before any submit (fix M4 tap/load + double-tap race).
        let armed = loaded && !submitted
        switch acceptMode {
        case "none":
            searchButton.isEnabled = false
            saveButton.isEnabled = false
            noteLabel.text = NSLocalizedString(
                "share.unavailable", comment: "Not available for this profile")
        case "searchOnly":
            searchButton.isEnabled = armed
            saveButton.isEnabled = false
            noteLabel.text = NSLocalizedString(
                "share.searchOnly", comment: "Search only right now")
        default:
            searchButton.isEnabled = armed
            saveButton.isEnabled = armed
            noteLabel.text = nil
        }
    }

    /// Pulls the single URL or text attachment. URLs over the cap
    /// are refused whole (a truncated URL is a different page);
    /// text is truncated to its cap.
    private func extractSharedItem() {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem])?
            .flatMap { $0.attachments ?? [] } ?? []
        if let provider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        }) {
            provider.loadItem(
                forTypeIdentifier: UTType.url.identifier, options: nil
            ) { [weak self] item, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    // Some hosts hand the URL over as a String.
                    let url = (item as? URL)
                        ?? (item as? String).flatMap { URL(string: $0) }
                    // Fix M4: a Hutatsu link is a first-class share
                    // (Dart opens Detail under its gate); refusing
                    // the hutatsu scheme here made that
                    // classification unreachable from the sheet.
                    if let url,
                       ["http", "https", "hutatsu"]
                           .contains(url.scheme ?? ""),
                       url.absoluteString.count <= Self.maxUrlLength {
                        self.sharedValue = url.absoluteString
                        self.isUrl = true
                        self.loaded = true
                        self.previewLabel.text = url.host ?? url.absoluteString
                        self.applyAcceptMode()
                    } else {
                        self.refuse()
                    }
                }
            }
            return
        }
        if let provider = providers.first(where: {
            $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
        }) {
            provider.loadItem(
                forTypeIdentifier: UTType.plainText.identifier, options: nil
            ) { [weak self] item, _ in
                DispatchQueue.main.async {
                    guard let self else { return }
                    let text = (item as? String)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    if text.isEmpty {
                        self.refuse()
                    } else {
                        self.sharedValue = String(text.prefix(Self.maxTextLength))
                        self.isUrl = false
                        self.loaded = true
                        self.previewLabel.text = self.sharedValue
                        self.applyAcceptMode()
                    }
                }
            }
            return
        }
        refuse()
    }

    private func refuse() {
        loaded = false
        searchButton.isEnabled = false
        saveButton.isEnabled = false
        noteLabel.text = NSLocalizedString(
            "share.unsupported", comment: "Only links and text can be shared")
    }

    @objc private func searchTapped() { submit(action: "search") }
    @objc private func saveTapped() { submit(action: "save") }

    @objc private func cancelTapped() {
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Writes the capped payload to the App Group inbox (deduped
    /// by value+action, oldest dropped past the cap) and opens
    /// the bare share link. Suite unavailable = refuse honestly
    /// instead of pretending the app received anything.
    private func submit(action: String) {
        // Fix M4: one submit only, and only after load; a tap
        // that arrives early/late is ignored, not a refusal.
        guard loaded, !submitted, let value = sharedValue else { return }
        // Mode may have flipped since load (expiry, profile):
        // re-render the honest state instead of refusing as if
        // the attachment were unsupported.
        guard acceptMode != "none",
              action == "search" || acceptMode == "full" else {
            applyAcceptMode()
            return
        }
        guard FileManager.default.containerURL(
                  forSecurityApplicationGroupIdentifier: Self.appGroup) != nil,
              let defaults = UserDefaults(suiteName: Self.appGroup) else {
            refuse()
            return
        }
        submitted = true
        searchButton.isEnabled = false
        saveButton.isEnabled = false
        var inbox = defaults.array(forKey: Self.inboxKey)
            as? [[String: Any]] ?? []
        inbox.removeAll {
            ($0["value"] as? String) == value
                && ($0["action"] as? String) == action
        }
        inbox.append([
            "id": UUID().uuidString,
            "value": value,
            "action": action,
            "createdAtMs": Int(Date().timeIntervalSince1970 * 1000),
        ])
        if inbox.count > Self.maxInboxItems {
            inbox.removeFirst(inbox.count - Self.maxInboxItems)
        }
        defaults.set(inbox, forKey: Self.inboxKey)
        // Fix M4: flush before waking the app, or its pickup can
        // read the inbox before this write is visible to it.
        defaults.synchronize()
        openApp()
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Extensions cannot call UIApplication.open; walk the
    /// responder chain for the application object. The link is
    /// bare — no query ever rides it.
    private func openApp() {
        guard let url = URL(string: "hutatsu://share") else { return }
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:], completionHandler: nil)
                return
            }
            responder = current.next
        }
    }
}
