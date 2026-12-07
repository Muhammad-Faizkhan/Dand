import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Key comes from ios/Flutter/Secrets.xcconfig (not committed) through Info.plist.
    if let key = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String,
       !key.isEmpty, !key.hasPrefix("$(") {
      GMSServices.provideAPIKey(key)
      hasMapsKey = true
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  /// Without a key the Maps SDK aborts the app on the first map, so Dart asks
  /// (MapsAvailability) and shows the OpenStreetMap view instead.
  private var hasMapsKey = false

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DandMaps") {
      let channel = FlutterMethodChannel(
        name: "dandcollection/maps", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        if call.method == "hasApiKey" {
          result(self?.hasMapsKey ?? false)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
