import ActivityKit
import AppIntents
import Foundation

/// Shared between the app and the widget extension. The intents only post a
/// notification: a Live Activity intent runs in the app's process, and the app
/// listens for these names.
struct StandbyActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var connectedAt: Date
    }

    var groupName: String
}

extension Notification.Name {
    static let standbyAcceptExternal = Notification.Name("standbysync.acceptExternal")
    static let standbyDenyExternal = Notification.Name("standbysync.denyExternal")
}

struct AcceptStandbyIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Accept"
    static var description = IntentDescription("Show Standby Mode on the connected display.")

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .standbyAcceptExternal, object: nil)
        return .result()
    }
}

struct DenyStandbyIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Deny"
    static var description = IntentDescription("Keep mirroring instead of showing Standby Mode.")

    func perform() async throws -> some IntentResult {
        NotificationCenter.default.post(name: .standbyDenyExternal, object: nil)
        return .result()
    }
}
