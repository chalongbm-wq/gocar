import CarPlay
import Flutter
import UIKit

/// Native Apple CarPlay Scene Delegate.
///
/// Default mode uses Audio Templates (`CPTabBarTemplate` + `CPListTemplate` +
/// `CPNowPlayingTemplate`) for `com.apple.developer.carplay-audio`, and stays
/// synced in real time when Live Radio stations, Favorites, or Recents change.
///
/// For an EV Charging POI build (`com.apple.developer.carplay-charging`), you
/// can present `EvCarPlayTemplateBuilder.buildTemplate(...)` as the root template.
@available(iOS 14.0, *)
class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var interfaceController: CPInterfaceController?
    private var retryCount = 0
    private let maxRetries = 8

    private var carPlayChannel: FlutterMethodChannel? {
        (UIApplication.shared.delegate as? AppDelegate)?.carPlayChannel
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        self.retryCount = 0

        let loadingTemplate = CPListTemplate(title: "GoCar Audio", sections: [])
        interfaceController.setRootTemplate(loadingTemplate, animated: false, completion: nil)

        registerInboundChannelHandlers()
        carPlayChannel?.invokeMethod("onCarPlayConnectionChanged", arguments: true)
        loadCatalogAndRenderTabs()
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        carPlayChannel?.invokeMethod("onCarPlayConnectionChanged", arguments: false)
        carPlayChannel?.setMethodCallHandler(nil)
        self.interfaceController = nil
    }

    private func registerInboundChannelHandlers() {
        carPlayChannel?.setMethodCallHandler { [weak self] call, result in
            guard let self = self else {
                result(nil)
                return
            }
            switch call.method {
            case "onCatalogUpdated":
                if let args = call.arguments as? [String: Any],
                   let categories = args["categories"] as? [[String: Any]],
                   !categories.isEmpty {
                    self.renderTabBar(categories: categories)
                }
                result(true)
            default:
                result(nil)
            }
        }
    }

    private func loadCatalogAndRenderTabs() {
        guard let channel = carPlayChannel else { return }

        channel.invokeMethod("getCatalog", arguments: nil) { [weak self] result in
            guard let self = self else { return }

            if let categories = result as? [[String: Any]], !categories.isEmpty {
                self.renderTabBar(categories: categories)
                return
            }

            if self.retryCount < self.maxRetries {
                self.retryCount += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    self.loadCatalogAndRenderTabs()
                }
            }
        }
    }

    private func renderTabBar(categories: [[String: Any]]) {
        guard let interfaceController = self.interfaceController else { return }

        var listTemplates: [CPListTemplate] = []

        // Apple CarPlay allows up to 4 tabs for Audio apps (Live Radio, Favorites, Recent, Curated).
        for category in categories.prefix(4) {
            let title = category["title"] as? String ?? "Media"
            let sfSymbol = category["sfSymbol"] as? String ?? "music.note"
            let rawItems = category["items"] as? [[String: Any]] ?? []

            let cpItems: [CPListItem] = rawItems.map { item in
                let mediaId = item["id"] as? String ?? ""
                let itemTitle = item["title"] as? String ?? ""
                let artist = item["artist"] as? String ?? ""
                let isLive = item["isLive"] as? Bool ?? false

                let detailText = isLive ? "LIVE • \(artist)" : artist
                let listItem = CPListItem(text: itemTitle, detailText: detailText)

                listItem.handler = { [weak self] _, completion in
                    self?.playItemAndShowNowPlaying(mediaId: mediaId)
                    completion()
                }
                return listItem
            }

            let section = CPListSection(items: cpItems)
            let listTemplate = CPListTemplate(title: title, sections: [section])
            listTemplate.tabTitle = title
            listTemplate.tabImage = UIImage(systemName: sfSymbol)
            listTemplate.emptyViewTitleVariants = ["ยังไม่มีรายการใน\(title)"]
            listTemplates.append(listTemplate)
        }

        let tabBarTemplate = CPTabBarTemplate(templates: listTemplates)
        interfaceController.setRootTemplate(tabBarTemplate, animated: false, completion: nil)
    }

    private func playItemAndShowNowPlaying(mediaId: String) {
        carPlayChannel?.invokeMethod("playMediaId", arguments: mediaId)

        guard let interfaceController = self.interfaceController else { return }
        let nowPlaying = CPNowPlayingTemplate.shared

        if interfaceController.topTemplate !== nowPlaying {
            interfaceController.pushTemplate(nowPlaying, animated: true, completion: nil)
        }
    }
}
