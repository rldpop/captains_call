import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Yes/no and OK popups drawn by iOS itself (lib/native_dialog.dart).
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CaptainsCallNativeDialog") {
      let channel = FlutterMethodChannel(name: "captains_call/dialog", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "show", let args = call.arguments as? [String: Any] else {
          result(FlutterMethodNotImplemented)
          return
        }
        AppDelegate.showNativeDialog(args, result: result)
      }
    }
  }

  private static func showNativeDialog(_ args: [String: Any], result: @escaping FlutterResult) {
    guard let host = topViewController() else {
      result(FlutterError(code: "no_view", message: "No view controller to present on", details: nil))
      return
    }
    let alert = UIAlertController(
      title: args["title"] as? String, message: args["message"] as? String, preferredStyle: .alert)
    alert.overrideUserInterfaceStyle = (args["dark"] as? Bool ?? false) ? .dark : .light
    if let cancel = args["cancel"] as? String {
      alert.addAction(UIAlertAction(title: cancel, style: .cancel) { _ in result(false) })
    }
    let destructive = args["destructive"] as? Bool ?? false
    let confirm = UIAlertAction(
      title: args["confirm"] as? String, style: destructive ? .destructive : .default
    ) { _ in result(true) }
    alert.addAction(confirm)
    if !destructive { alert.preferredAction = confirm }
    host.present(alert, animated: true)
  }

  private static func topViewController() -> UIViewController? {
    let window = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var top = window?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }
}
