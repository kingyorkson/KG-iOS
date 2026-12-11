import SwiftUI
import UIKit

/// Scene delegate for the non-interactive external display (AirPlay / HDMI).
/// The phone stays a full touch editor; this window only renders.
final class ExternalSceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        Task { @MainActor in
            self.install(in: windowScene)
        }
    }

    @MainActor
    private func install(in windowScene: UIWindowScene) {
        let host = UIHostingController(
            rootView: ExternalDisplayView().environmentObject(AppStore.shared)
        )
        host.view.backgroundColor = .black

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        self.window = window
    }
}
