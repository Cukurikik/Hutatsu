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

    private var sharedValue: String?
    private var isUrl = false
    private let titleLabel = UILabel()
    private let previewLabel = UILabel()
    private let noteLabel = UILabel()
    private let searchButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)

    private var acceptMode: String {
        let mode = UserDefaults(suiteName: Self.appGroup)?
            .string(forKey: Self.acceptModeKey) ?? ""
        return ["full", "searchOnly", "none"].contains(mode)
            ? mode : "searchOnly"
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
        switch acceptMode {
        case "none":
            searchButton.isEnabled = false
            saveButton.isEnabled = false
            noteLabel.text = NSLocalizedString(
                "share.unavailable", comment: "Not available for this profile")
        case "searchOnly":
            searchButton.isEnabled = true
            saveButton.isEnabled = false
            noteLabel.text = NSLocalizedString(
                "share.searchOnly", comment: "Search only right now")
        default:
            searchButton.isEnabled = true
            saveButton.isEnabled = true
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
                    if let url = item as? URL,
                       url.scheme == "http" || url.scheme == "https",
                       url.absoluteString.count <= Self.maxUrlLength {
                        self.sharedValue = url.absoluteString
                        self.isUrl = true
                        self.previewLabel.text = url.host ?? url.absoluteString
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
                        self.previewLabel.text = self.sharedValue
                    }
                }
            }
            return
        }
        refuse()
    }

    private func refuse() {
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
        guard let value = sharedValue,
              acceptMode != "none",
              action == "search" || acceptMode == "full",
              let defaults = UserDefaults(suiteName: Self.appGroup) else {
            refuse()
            return
        }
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
