import CarPlay
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
    /// Single shared FlutterEngine used by both the iPhone [SceneDelegate] and
    /// [CarPlaySceneDelegate]. This ensures launching directly from a car's
    /// CarPlay dashboard works even when the phone app is closed.
    lazy var sharedFlutterEngine: FlutterEngine = {
        let engine = FlutterEngine(name: "gocar_shared_engine")
        engine.run()
        GeneratedPluginRegistrant.register(with: engine)
        return engine
    }()

    lazy var carPlayChannel: FlutterMethodChannel = {
        FlutterMethodChannel(
            name: "com.gocar.app/carplay",
            binaryMessenger: sharedFlutterEngine.binaryMessenger
        )
    }()

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // Warm up the shared engine so audio_service and CarPlayBridge are ready.
        _ = sharedFlutterEngine
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    override func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        if connectingSceneSession.role == .carTemplateApplication {
            return UISceneConfiguration(
                name: "CarPlay Configuration",
                sessionRole: connectingSceneSession.role
            )
        }
        return UISceneConfiguration(
            name: "Default Configuration",
            sessionRole: connectingSceneSession.role
        )
    }
}
