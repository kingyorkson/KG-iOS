import ActivityKit
import SwiftUI
import WidgetKit

struct StandbyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StandbyActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "tv")
                    Text("StandbySync")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(.secondary)

                Text(context.attributes.groupName)
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)

                Text("Show this layout on the connected display?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button(intent: AcceptStandbyIntent()) {
                        Text("Accept")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color(red: 0.24, green: 0.86, blue: 0.59), in: Capsule())
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)

                    Button(intent: DenyStandbyIntent()) {
                        Text("Deny")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.12), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.043, green: 0.071, blue: 0.125))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "tv")
                        .font(.title2)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Standby Mode")
                            .font(.caption.weight(.semibold))
                        Text(context.attributes.groupName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        Button(intent: AcceptStandbyIntent()) {
                            Text("Accept")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(Color(red: 0.24, green: 0.86, blue: 0.59), in: Capsule())
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)

                        Button(intent: DenyStandbyIntent()) {
                            Text("Deny")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.12), in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } compactLeading: {
                Image(systemName: "tv")
            } compactTrailing: {
                Image(systemName: "sparkles")
            } minimal: {
                Image(systemName: "tv")
            }
            .keylineTint(Color(red: 0.95, green: 0.76, blue: 0.31))
        }
    }
}

@main
struct StandbyWidgetBundle: WidgetBundle {
    var body: some Widget {
        StandbyLiveActivity()
    }
}
