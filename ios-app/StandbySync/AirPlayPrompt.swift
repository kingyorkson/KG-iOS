import ActivityKit
import Foundation
import UserNotifications

/// Nonisolated identifiers shared by the notification and Live Activity paths.
enum AirPlayPromptIDs {
    static let category = "standbysync.external"
    static let acceptAction = "standbysync.external.accept"
    static let denyAction = "standbysync.external.deny"
}

/// Presents the Ask/Allow/Deny prompt for an external display: a local
/// notification with Accept/Deny buttons plus a Live Activity for the same
/// choice. Both paths funnel back into AppStore.
@MainActor
final class AirPlayPrompt {
    static let shared = AirPlayPrompt()

    static let category = AirPlayPromptIDs.category
    static let acceptAction = AirPlayPromptIDs.acceptAction
    static let denyAction = AirPlayPromptIDs.denyAction

    private var activity: Activity<StandbyActivityAttributes>?

    func prompt(groupName: String) {
        postNotification(groupName: groupName)
        startActivity(groupName: groupName)
    }

    private func postNotification(groupName: String) {
        let content = UNMutableNotificationContent()
        content.title = "Standby Mode"
        content.body = "Show “\(groupName)” on the connected display?"
        content.categoryIdentifier = Self.category
        content.sound = .default
        content.userInfo = ["group": groupName]

        let request = UNNotificationRequest(
            identifier: "standbysync.external.prompt",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private func startActivity(groupName: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard activity == nil else { return }

        let attributes = StandbyActivityAttributes(groupName: groupName)
        let state = StandbyActivityAttributes.ContentState(connectedAt: Date())
        do {
            activity = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil)
            )
        } catch {
            // Live Activities can be disabled by the user; the notification and
            // the in-app sheet still work.
            activity = nil
        }
    }

    func finish() {
        let current = activity
        activity = nil
        Task {
            await current?.end(nil, dismissalPolicy: .immediate)
        }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [
            "standbysync.external.prompt"
        ])
    }
}
