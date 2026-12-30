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

    func ensurePlaybackAudioSessionIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        // Never re-call setCategory when already in .playback: reconfiguring the
        // audio session while WKWebView or AVPlayer is playing interrupts audio!
        if session.category == .playback {
            return
        }
        do {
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
        ensurePlaybackAudioSessionIfNeeded()
        application.beginReceivingRemoteControlEvents()
        _ = sharedFlutterEngine
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    override func applicationDidBecomeActive(_ application: UIApplication) {
        ensurePlaybackAudioSessionIfNeeded()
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
