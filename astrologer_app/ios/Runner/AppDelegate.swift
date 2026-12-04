import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentInteractionControllerDelegate {
  private let captureShieldTag = 0x5EC0

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // iOS cannot block screenshots, but it can hide app content while the screen is being
    // recorded, mirrored, AirPlayed or shared, so cover the windows whenever that is happening.
    NotificationCenter.default.addObserver(
      self, selector: #selector(updateCaptureShield),
      name: UIScreen.capturedDidChangeNotification, object: nil)
    NotificationCenter.default.addObserver(
      self, selector: #selector(updateCaptureShield),
      name: UIScene.didActivateNotification, object: nil)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // "grahvarta/downloads": save generated files (e.g. the Payment Report PDF) where the Files
    // app shows them (On My iPhone › Grahvarta Astro) and open them in a preview.
    if let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "GrahvartaDownloads")?.messenger() {
      FlutterMethodChannel(name: "grahvarta/downloads", binaryMessenger: messenger).setMethodCallHandler { [weak self] call, result in
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "save":
          guard let data = (args["bytes"] as? FlutterStandardTypedData)?.data else {
            result(FlutterError(code: "save_failed", message: "No data", details: nil)); return
          }
          let name = (args["name"] as? String) ?? "download.pdf"
          do {
            let dir = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            var url = dir.appendingPathComponent(name)
            var i = 1
            while FileManager.default.fileExists(atPath: url.path) {
              url = dir.appendingPathComponent(name.replacingOccurrences(of: ".pdf", with: " (\(i)).pdf")); i += 1
            }
            try data.write(to: url, options: .atomic)
            result(url.path)
          } catch {
            result(FlutterError(code: "save_failed", message: error.localizedDescription, details: nil))
          }
        case "open":
          guard let path = args["ref"] as? String else { result(false); return }
          DispatchQueue.main.async {
            let preview = UIDocumentInteractionController(url: URL(fileURLWithPath: path))
            preview.delegate = self
            self?.filePreview = preview
            result(preview.presentPreview(animated: true))
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  private var filePreview: UIDocumentInteractionController?

  @objc private func updateCaptureShield() {
    DispatchQueue.main.async {
      for scene in UIApplication.shared.connectedScenes {
        guard let windowScene = scene as? UIWindowScene else { continue }
        let captured = windowScene.screen.isCaptured
        for window in windowScene.windows {
          let existing = window.viewWithTag(self.captureShieldTag)
          if captured, existing == nil {
            let shield = UIView(frame: window.bounds)
            shield.tag = self.captureShieldTag
            shield.backgroundColor = .black
            shield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            let label = UILabel()
            label.text = "Screen sharing is disabled for your privacy"
            label.textColor = .white
            label.font = .systemFont(ofSize: 15, weight: .medium)
            label.textAlignment = .center
            label.numberOfLines = 0
            label.translatesAutoresizingMaskIntoConstraints = false
            shield.addSubview(label)
            NSLayoutConstraint.activate([
              label.centerXAnchor.constraint(equalTo: shield.centerXAnchor),
              label.centerYAnchor.constraint(equalTo: shield.centerYAnchor),
              label.widthAnchor.constraint(lessThanOrEqualTo: shield.widthAnchor, constant: -48),
            ])
            window.addSubview(shield)
          } else if !captured {
            existing?.removeFromSuperview()
          } else if let existing = existing {
            window.bringSubviewToFront(existing)
          }
        }
      }
    }
  }

  // Present file previews over whatever screen is showing
  func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController {
    var top = UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.windows.first(where: { $0.isKeyWindow }) }
      .first?.rootViewController ?? UIViewController()
    while let presented = top.presentedViewController { top = presented }
    return top
  }
}
