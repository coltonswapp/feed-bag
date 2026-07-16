//
//  SceneDelegate.swift
//  feed-bag
//
//  Created by Colton Swapp on 4/4/26.
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?


    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // Use this method to optionally configure and attach the UIWindow `window` to the provided UIWindowScene `scene`.
        // If using a storyboard, the `window` property will automatically be initialized and attached to the scene.
        // This delegate does not imply the connecting scene or session are new (see `application:configurationForConnectingSceneSession` instead).
        guard let windowScene = (scene as? UIWindowScene) else { return }
        window = UIWindow(windowScene: windowScene)
        UserSettings.applyFeedingPreferenceDefaultsFromLocaleIfNeeded()
        UserSettings.mirrorFeedingPreferencesToAppGroup()
        window?.tintColor = UserSettings.accentColor.uiColor
        window?.rootViewController = UINavigationController(rootViewController: MainViewController(nibName: nil, bundle: nil))
        window?.makeKeyAndVisible()
        if let url = connectionOptions.urlContexts.first?.url {
            handleIncomingDeepLink(url)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let url = URLContexts.first?.url else { return }
        handleIncomingDeepLink(url)
    }

    /// Routes both the Live Activity `feedbag://active-feeding` link and the widget `feedbag://add-bottle` quick-add link.
    private func handleIncomingDeepLink(_ url: URL) {
        if FeedBagDeepLink.matchesOpenActiveFeeding(url) {
            routeOpenActiveFeedingDeepLink()
        } else if FeedBagDeepLink.matchesOpenAddBottle(url) {
            routeOpenAddBottleDeepLink()
        }
    }

    /// Also used from `AppDelegate.application(_:open:options:)` when the URL is not routed through the scene.
    func routeOpenActiveFeedingDeepLink() {
        DispatchQueue.main.async { [weak self] in
            guard let nav = self?.window?.rootViewController as? UINavigationController,
                  let main = nav.viewControllers.first as? MainViewController else { return }
            main.presentActiveFeedingFromLiveActivityDeepLink()
        }
    }

    func routeOpenAddBottleDeepLink() {
        DispatchQueue.main.async { [weak self] in
            guard let nav = self?.window?.rootViewController as? UINavigationController,
                  let main = nav.viewControllers.first as? MainViewController else { return }
            main.presentAddBottleFromWidgetDeepLink()
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        // Called as the scene is being released by the system.
        // This occurs shortly after the scene enters the background, or when its session is discarded.
        // Release any resources associated with this scene that can be re-created the next time the scene connects.
        // The scene may re-connect later, as its session was not necessarily discarded (see `application:didDiscardSceneSessions` instead).
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Live Activity + main list sync happens in `MainViewController` on
        // `UIApplication.didBecomeActiveNotification` so the UI updates after ActivityKit hydrates.
    }

    func sceneWillResignActive(_ scene: UIScene) {
        // Called when the scene will move from an active state to an inactive state.
        // This may occur due to temporary interruptions (ex. an incoming phone call).
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        // Called as the scene transitions from the background to the foreground.
        // Use this method to undo the changes made on entering the background.
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        // Called as the scene transitions from the foreground to the background.
        // Use this method to save data, release shared resources, and store enough scene-specific state information
        // to restore the scene back to its current state.
    }


}

