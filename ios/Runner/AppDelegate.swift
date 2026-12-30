import AVFoundation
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

    func configurePlaybackAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            // .playback automatically routes to Bluetooth A2DP, AirPlay, and CarPlay.
            // Passing .allowBluetooth with .playback throws OSStatus -50 on iOS and
            // falls back to .soloAmbient (which stops audio on app switch).
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            NSLog("GoCar AVAudioSession configure failed: \(error.localizedDescription)")
        }
    }

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        configurePlaybackAudioSession()
        _ = sharedFlutterEngine
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    override func applicationDidBecomeActive(_ application: UIApplication) {
        // Restore playback audio session after returning from background/rotation
        // so WKWebView YouTube audio never stays muted.
        configurePlaybackAudioSession()
        super.applicationDidBecomeActive(application)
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
