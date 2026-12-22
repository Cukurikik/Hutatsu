import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var mangayomiCloudflareBridge: MangayomiCloudflareBridge?
  private var phoneVoiceSearchBridge: PhoneVoiceSearchBridge?
  private var mpvPictureInPicture: AnyObject?
  private var discordPresenceBridge: DiscordPresenceBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Ronde 74: BGTaskScheduler handlers must be registered
    // before the app finishes launching, or a background launch
    // has no handler to deliver to.
    HutatsuBackgroundTasks.register()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    if #available(iOS 16.0, *) {
      let textures = MpvTextureRegistry(registry: engineBridge.pluginRegistry)
      GeneratedPluginRegistrant.register(with: textures)
      if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MpvPictureInPicture") {
        mpvPictureInPicture = MpvPictureInPicture(messenger: registrar.messenger(), textures: textures)
      }
    } else {
      GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    }
    // Phone-remote bridge (Keychain pairing, Bonjour discovery, QR scan, Live Activity).
    // No player handler on iPhone: it is only the remote, never the receiver.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppleCompanionServices") {
      AppleCompanionServices.register(messenger: registrar.messenger(), presenter: nil)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DiscordPresenceBridge") {
      discordPresenceBridge?.dispose()
      discordPresenceBridge = DiscordPresenceBridge(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PhoneVoiceSearchBridge") {
      phoneVoiceSearchBridge?.dispose()
      phoneVoiceSearchBridge = PhoneVoiceSearchBridge(messenger: registrar.messenger())
    }

    // Device channel (F3): the iOS/tvOS twin of Android's device bridge.
    // Same channel name, same `isTv` method, same bool reply, so Dart's
    // resolveAppleTv() gets a definitive answer on Apple platforms too
    // instead of guessing from the OS version string (which has no tvOS
    // token on the simulator). Dart reports tvOS as iOS; the interface
    // idiom is the source of truth. Android-only methods on this channel
    // (e.g. `mpvLibraryPath`) stay not-implemented here.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HutatsuDeviceChannel") {
      let channel = FlutterMethodChannel(
        name: "com.hutatsu.app/device",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        guard call.method == "isTv" else {
          result(FlutterMethodNotImplemented)
          return
        }
        result(UIDevice.current.userInterfaceIdiom == .tv)
      }
    }

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MangayomiCloudflareBridge") {
      let channel = FlutterMethodChannel(
        name: "hutatsu/mihon",
        binaryMessenger: registrar.messenger()
      )
      let bridge = MangayomiCloudflareBridge()
      mangayomiCloudflareBridge = bridge
      channel.setMethodCallHandler { [weak bridge] call, result in
        bridge?.handle(call, result: result) ?? result(FlutterMethodNotImplemented)
      }
    }

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MangaTranslationBridge") {
      let channel = FlutterMethodChannel(
        name: "hutatsu/manga_translation",
        binaryMessenger: registrar.messenger()
      )
      let bridge = MangaTranslationBridge()
      channel.setMethodCallHandler(bridge.handle)
    }

    // Novel-fetch channel: the iOS twin of Android's NovelHttp. The LNReader
    // plugin's HTTP goes through URLSession here instead of Dart's HTTP client,
    // because URLSession rides the system TLS stack (a Safari-like fingerprint)
    // that Cloudflare-gated novel hosts like webnovel.com let through — Dart's
    // fingerprint gets 403'd and no header block fixes that. Dart falls back to
    // its own request if this channel throws, so nothing regresses.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NovelHttp") {
      let channel = FlutterMethodChannel(
        name: "hutatsu/novel_http",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        guard call.method == "request" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let args = call.arguments as? [String: Any],
              let urlStr = args["url"] as? String,
              let url = URL(string: urlStr) else {
          result(FlutterError(code: "bad_args", message: "url required", details: nil))
          return
        }
        let method = (args["method"] as? String ?? "GET").uppercased()
        let headers = args["headers"] as? [String: String] ?? [:]
        let body = args["body"] as? String

        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = method
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        if let body = body { req.httpBody = body.data(using: .utf8) }

        // JUNI-SEC2: refuse non-public initial hosts here too
        // (Dart already checks), and guard every redirect hop
        // through the session delegate below, so a public
        // source can never redirect the plugin's body-reading
        // fetch into the LAN. Default configuration: system
        // cookie storage persists a session/CF cookie between
        // requests, mirroring the Android in-memory jar.
        if NovelHttpGuard.isPrivateHost(url.host ?? "") {
          result(FlutterError(code: "novel_http_failed",
                              message: "Fetch blocked: non-public host",
                              details: nil))
          return
        }
        let task = NovelHttpGuard.session.dataTask(with: req) { data, response, error in
          if let error = error {
            DispatchQueue.main.async {
              result(FlutterError(code: "novel_http_failed",
                                  message: error.localizedDescription, details: nil))
            }
            return
          }
          let http = response as? HTTPURLResponse
          let status = http?.statusCode ?? 0
          let finalUrl = http?.url?.absoluteString ?? urlStr
          let bodyStr = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
          // Response headers travel too: some plugins read a page count,
          // content-type or token off them and fail without one.
          var respHeaders: [String: String] = [:]
          for (k, v) in http?.allHeaderFields ?? [:] {
            if let key = k as? String { respHeaders[key] = String(describing: v) }
          }
          DispatchQueue.main.async {
            result([
              "status": status, "body": bodyStr, "url": finalUrl,
              "headers": respHeaders,
            ])
          }
        }
        task.resume()
      }
    }
  }
}

/// JUNI-SEC2 redirect guard for the LNReader novel fetch: the
/// plugin chooses the URL and reads the body, so a redirect to
/// a private/loopback/link-local host is refused (nil request)
/// before its body is read. Literal check mirroring the Dart
/// `isPublicHost` boundary; DNS rebinding is outside it.
final class NovelHttpGuard: NSObject, URLSessionTaskDelegate {
  static let shared = NovelHttpGuard()
  static let session = URLSession(
    configuration: .default, delegate: shared, delegateQueue: nil)

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    if let host = request.url?.host, NovelHttpGuard.isPrivateHost(host) {
      completionHandler(nil)
    } else {
      completionHandler(request)
    }
  }

  static func isPrivateHost(_ rawHost: String) -> Bool {
    var name = rawHost.lowercased()
    while name.hasSuffix(".") { name.removeLast() }
    if name.isEmpty { return true }
    let suffixes = [".localhost", ".local", ".internal", ".home.arpa",
                    ".lan", ".home", ".corp", ".intranet",
                    ".localdomain", ".private"]
    if name == "localhost" || suffixes.contains(where: name.hasSuffix) {
      return true
    }
    if !name.contains(".") && !name.contains(":") { return true }
    if name.contains(":") {
      if name == "::" || name == "::1" { return true }
      if name.hasPrefix("::ffff:") {
        let tail = String(name.dropFirst("::ffff:".count))
        let parts = tail.split(separator: ".").map { Int($0) }
        if parts.count == 4, parts.allSatisfy({ $0 != nil }) {
          return isPrivateIpv4(parts.map { $0! })
        }
        return true
      }
      let first = name.split(separator: ":").first
        .flatMap { Int($0, radix: 16) } ?? 0
      if (0xfe80...0xfeff).contains(first) { return true }
      if (0xfc00...0xfdff).contains(first) { return true }
      if first >= 0xff00 { return true }
      if name.hasPrefix("2001:db8:") || name.hasPrefix("64:ff9b:1:") {
        return true
      }
      return false
    }
    let labels = name.split(separator: ".").map(String.init)
    let numericish = labels.allSatisfy {
      $0.allSatisfy { $0.isNumber } || $0.hasPrefix("0x")
    }
    if !numericish { return false }
    if labels.count != 4 { return true }
    var octets: [Int] = []
    for part in labels {
      if part.count > 1 && part.hasPrefix("0") { return true }
      guard let value = Int(part), (0...255).contains(value) else {
        return true
      }
      octets.append(value)
    }
    return isPrivateIpv4(octets)
  }

  private static func isPrivateIpv4(_ o: [Int]) -> Bool {
    let a = o[0], b = o[1]
    return a == 0 || a == 10 || a == 127
      || (a == 100 && (64...127).contains(b))
      || (a == 169 && b == 254)
      || (a == 172 && (16...31).contains(b))
      || (a == 192 && (b == 0 || b == 168))
      || (a == 198 && (b == 18 || b == 19 || b == 51))
      || (a == 203 && b == 0)
      || a >= 224
  }
}
