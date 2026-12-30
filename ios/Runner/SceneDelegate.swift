import Flutter
import UIKit

/// Manages the main iPhone/iPad window scene attached to [AppDelegate.sharedFlutterEngine].
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene,
              let appDelegate = UIApplication.shared.delegate as? AppDelegate else {
            return
        }

        appDelegate.configurePlaybackAudioSession()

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
        (UIApplication.shared.delegate as? AppDelegate)?.configurePlaybackAudioSession()
    }

    func sceneWillResignActive(_ scene: UIScene) {
        (UIApplication.shared.delegate as? AppDelegate)?.configurePlaybackAudioSession()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        (UIApplication.shared.delegate as? AppDelegate)?.configurePlaybackAudioSession()
    }
}
