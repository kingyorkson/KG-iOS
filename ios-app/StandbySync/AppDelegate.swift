import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let accept = UNNotificationAction(
            identifier: AirPlayPromptIDs.acceptAction,
            title: "Accept",
            options: [.foreground]
        )
        let deny = UNNotificationAction(
            identifier: AirPlayPromptIDs.denyAction,
            title: "Deny",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: AirPlayPromptIDs.category,
            actions: [accept, deny],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }

        NotificationCenter.default.addObserver(
            forName: UIScreen.didConnectNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                AppStore.shared.externalDisplayDidConnect()
            }
        }

        NotificationCenter.default.addObserver(
            forName: UIScreen.didDisconnectNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                AppStore.shared.externalDisplayDidDisconnect()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .standbyAcceptExternal, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                AppStore.shared.acceptExternal()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .standbyDenyExternal, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                AppStore.shared.denyExternal()
            }
        }

        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        switch response.actionIdentifier {
        case AirPlayPromptIDs.acceptAction:
            await MainActor.run { AppStore.shared.acceptExternal() }
        case AirPlayPromptIDs.denyAction:
            await MainActor.run { AppStore.shared.denyExternal() }
        default:
            break
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
