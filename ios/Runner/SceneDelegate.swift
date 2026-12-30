import Flutter
import UIKit

/// Manages the main iPhone/iPad window scene attached to [AppDelegate.sharedFlutterEngine].
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var backgroundResumeTaskId: UIBackgroundTaskIdentifier = .invalid

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene,
              let appDelegate = UIApplication.shared.delegate as? AppDelegate else {
            return
        }

        appDelegate.ensurePlaybackAudioSessionIfNeeded()

        let window = UIWindow(windowScene: windowScene)
        let flutterVC = FlutterViewController(
            engine: appDelegate.sharedFlutterEngine,
            nibName: nil,
            bundle: nil
        )
        window.rootViewController = flutterVC
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        endBackgroundResumeTask()
        (UIApplication.shared.delegate as? AppDelegate)?.ensurePlaybackAudioSessionIfNeeded()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        // Do NOT reconfigure AVAudioSession on resign/background (doing so interrupts
        // active WKWebView/AVPlayer audio). Instead, request a short background task
        // window so Flutter/WebKit can smoothly keep active media playing.
        endBackgroundResumeTask()
        backgroundResumeTaskId = UIApplication.shared.beginBackgroundTask(
            withName: "GoCarBackgroundAudioTransition"
        ) { [weak self] in
            self?.endBackgroundResumeTask()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            self?.endBackgroundResumeTask()
        }
    }

    private func endBackgroundResumeTask() {
        if backgroundResumeTaskId != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundResumeTaskId)
            backgroundResumeTaskId = .invalid
        }
    }
}
