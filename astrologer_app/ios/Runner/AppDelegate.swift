import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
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
  }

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
}
