import UIKit
import UniformTypeIdentifiers

/// "Share → Sift" from Safari, Instagram, TikTok, YouTube, X...
///
/// The extension doesn't talk to the server itself (the app owns the sign-in
/// tokens). It finds the link, adds it to a queue in the shared App Group and
/// shows a short confirmation. The app picks the queue up the next time it
/// opens or comes to the foreground (and can be opened right from here), then
/// saves the link, offline-safe.
@objc(ShareViewController)  // plain ObjC name: Info.plist names it without a module prefix
final class ShareViewController: UIViewController {
  private static let queueKey = "sift.pending_shares"

  private let card = UIView()
  private let icon = UIImageView()
  private let titleLabel = UILabel()
  private let bodyLabel = UILabel()
  private let openButton = UIButton(type: .system)
  private let doneButton = UIButton(type: .system)
  private var finished = false

  private var appGroup: String? {
    // Set from CUSTOM_GROUP_ID; xcross rewrites it to the group the profile grants.
    guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String,
          !group.isEmpty, !group.hasPrefix("$") else { return nil }
    return group
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    buildUI()
    showWorking()
    Task { await handleShare() }
  }

  // MARK: - share handling

  private func handleShare() async {
    let texts = await collectSharedText()
    guard !texts.isEmpty else {
      show(title: "Nothing to save",
           body: "Sift saves links to posts, videos and articles. This share didn't include one.",
           success: false)
      return
    }
    guard enqueue(texts) else {
      show(title: "Couldn't save",
           body: "Open Sift once, then try sharing again.",
           success: false)
      return
    }
    show(title: "Saved to Sift",
         body: "Sift will summarise it and file it in the right category.",
         success: true)
    // close on its own after a moment
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in self?.finish() }
  }

  /// Links (and text that may contain links) from the share sheet.
  private func collectSharedText() async -> [String] {
    var out: [String] = []
    let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
    for item in items {
      for provider in item.attachments ?? [] {
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) as? URL,
           !url.isFileURL {
          out.append(url.absoluteString)
        } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                  let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) as? String {
          out.append(text)
        }
      }
      // some apps only put the link in the item's text
      if out.isEmpty, let text = item.attributedContentText?.string, !text.isEmpty {
        out.append(text)
      }
    }
    // keep only entries with a link in them
    return out
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { $0.range(of: "https?://", options: [.regularExpression, .caseInsensitive]) != nil }
  }

  private func enqueue(_ texts: [String]) -> Bool {
    guard let group = appGroup, let defaults = UserDefaults(suiteName: group) else { return false }
    var queue = defaults.stringArray(forKey: Self.queueKey) ?? []
    queue.append(contentsOf: texts)
    defaults.set(Array(queue.suffix(50)), forKey: Self.queueKey)
    return true
  }

  // MARK: - actions

  @objc private func openApp() {
    guard let url = URL(string: "sift://share") else { return finish() }
    // Extensions can't call UIApplication.shared; walk the responder chain to it.
    var responder: UIResponder? = self
    let selector = NSSelectorFromString("openURL:options:completionHandler:")
    while let r = responder {
      if let app = r as? UIApplication, app.responds(to: selector) {
        typealias OpenURL = @convention(c) (NSObject, Selector, URL, NSDictionary, Any?) -> Void
        let imp = app.method(for: selector)
        unsafeBitCast(imp, to: OpenURL.self)(app, selector, url, NSDictionary(), nil)
        break
      }
      responder = r.next
    }
    finish()
  }

  @objc private func finish() {
    guard !finished else { return }
    finished = true
    extensionContext?.completeRequest(returningItems: nil)
  }

  // MARK: - UI

  private func buildUI() {
    view.backgroundColor = UIColor.black.withAlphaComponent(0.25)

    card.translatesAutoresizingMaskIntoConstraints = false
    card.backgroundColor = UIColor(red: 0.984, green: 0.965, blue: 0.925, alpha: 1) // warm cream
    card.layer.cornerRadius = 24
    card.layer.shadowColor = UIColor.black.cgColor
    card.layer.shadowOpacity = 0.18
    card.layer.shadowRadius = 24
    card.layer.shadowOffset = CGSize(width: 0, height: 8)
    view.addSubview(card)

    icon.translatesAutoresizingMaskIntoConstraints = false
    icon.contentMode = .scaleAspectFit
    icon.tintColor = UIColor(red: 0.69, green: 0.53, blue: 0.24, alpha: 1) // gold

    titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
    titleLabel.textColor = UIColor(red: 0.13, green: 0.10, blue: 0.07, alpha: 1)
    titleLabel.textAlignment = .center

    bodyLabel.font = .systemFont(ofSize: 15)
    bodyLabel.textColor = UIColor(red: 0.42, green: 0.38, blue: 0.33, alpha: 1)
    bodyLabel.textAlignment = .center
    bodyLabel.numberOfLines = 0

    openButton.setTitle("Open Sift", for: .normal)
    openButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
    openButton.setTitleColor(UIColor(red: 0.13, green: 0.10, blue: 0.07, alpha: 1), for: .normal)
    openButton.backgroundColor = UIColor(red: 0.91, green: 0.78, blue: 0.48, alpha: 1)
    openButton.layer.cornerRadius = 22
    openButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
    openButton.addTarget(self, action: #selector(openApp), for: .touchUpInside)

    doneButton.setTitle("Done", for: .normal)
    doneButton.titleLabel?.font = .systemFont(ofSize: 17)
    doneButton.tintColor = UIColor(red: 0.42, green: 0.38, blue: 0.33, alpha: 1)
    doneButton.addTarget(self, action: #selector(finish), for: .touchUpInside)

    let stack = UIStackView(arrangedSubviews: [icon, titleLabel, bodyLabel, openButton, doneButton])
    stack.axis = .vertical
    stack.spacing = 10
    stack.setCustomSpacing(18, after: bodyLabel)
    stack.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(stack)

    NSLayoutConstraint.activate([
      card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
      card.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.82),
      card.widthAnchor.constraint(lessThanOrEqualToConstant: 380),
      stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 26),
      stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
      stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
      stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
      icon.heightAnchor.constraint(equalToConstant: 44),
    ])
  }

  private func showWorking() {
    icon.image = UIImage(systemName: "sparkles")
    titleLabel.text = "Saving…"
    bodyLabel.text = " "
    openButton.isHidden = true
  }

  private func show(title: String, body: String, success: Bool) {
    DispatchQueue.main.async {
      self.icon.image = UIImage(systemName: success ? "checkmark.circle.fill" : "exclamationmark.circle")
      self.titleLabel.text = title
      self.bodyLabel.text = body
      self.openButton.isHidden = !success
    }
  }
}
