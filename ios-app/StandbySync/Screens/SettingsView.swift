import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore

    @State private var sendingBattery = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("When a display connects", selection: $store.airplaySetting) {
                        ForEach(AirPlaySetting.allCases) { setting in
                            Text(setting.title).tag(setting)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(store.airplaySetting.detail)
                        .font(.caption)
                        .foregroundStyle(SSTheme.dim)

                    if store.externalActive {
                        LabeledContent("Display") {
                            Text(store.externalApproved ? "Showing Standby" : "Connected")
                                .foregroundStyle(store.externalApproved ? SSTheme.ok : SSTheme.accent)
                        }
                        if store.pendingExternalPrompt {
                            HStack(spacing: 10) {
                                Button("Accept") { store.acceptExternal() }
                                    .buttonStyle(.borderedProminent)
                                    .tint(SSTheme.ok)
                                Button("Deny") { store.denyExternal() }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                } header: {
                    Text("External display")
                } footer: {
                    Text("The iPhone stays a touch editor while the TV shows the layout. With Ask, you get a notification and a Live Activity with Accept and Deny.")
                        .font(.caption)
                }

                Section {
                    if let group = store.activeGroup {
                        LabeledContent("Active group", value: group.name)
                    }
                    ForEach(store.devices) { device in
                        Menu {
                            Button("No group") {
                                Task { await store.assign(device: device, group: nil) }
                            }
                            ForEach(store.groups) { group in
                                Button(group.name) {
                                    Task { await store.assign(device: device, group: group) }
                                }
                            }
                        } label: {
                            LabeledContent(device.name) {
                                Text(assignedName(device))
                                    .foregroundStyle(SSTheme.dim)
                            }
                        }
                    }
                    if store.devices.isEmpty {
                        Text("Pair a TV in My Devices to assign a group.")
                            .font(.caption)
                            .foregroundStyle(SSTheme.dim)
                    }
                } header: {
                    Text("Groups on TVs")
                } footer: {
                    Text("The active group is what you edit. Each TV can show a different group.")
                        .font(.caption)
                }

                Section {
                    if store.battery.isEmpty {
                        Text("No battery readings yet. Connect a controller or keep the app open for a moment.")
                            .font(.caption)
                            .foregroundStyle(SSTheme.dim)
                    } else {
                        ForEach(store.battery, id: \.label) { report in
                            HStack {
                                Text(report.label)
                                Spacer()
                                Text("\(report.level)%")
                                    .font(.body.monospacedDigit())
                                    .foregroundStyle(report.level > 20 ? SSTheme.text : SSTheme.warn)
                            }
                        }
                    }

                    Button {
                        sendingBattery = true
                        Task {
                            await store.pushBatteryIfHome()
                            sendingBattery = false
                        }
                    } label: {
                        HStack {
                            Label("Send to TV now", systemImage: "paperplane")
                            Spacer()
                            if sendingBattery { ProgressView().tint(SSTheme.accent) }
                        }
                        .foregroundStyle(SSTheme.accent)
                    }
                    .disabled(sendingBattery)
                } header: {
                    Text("Battery")
                } footer: {
                    Text("The phone sends its battery (and any controller) to the TV only while the TV answers on your Wi-Fi. The TV hides readings older than two minutes.\n\nShortcuts: open standbysync://battery?level=87&label=iPhone to send an exact reading.")
                        .font(.caption)
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    Link("Widget pack format", destination: URL(string: "https://kingyorkson.github.io/KG-iOS/packs/format.html")!)
                    Link("StandbySync on GitHub", destination: URL(string: "https://github.com/kingyorkson/KG-iOS")!)
                }

                Section {
                    Text("Layouts and packs sync through your private Supabase account. The Roku only ever sees the group assigned to it. No analytics, no ads.")
                        .font(.caption)
                        .foregroundStyle(SSTheme.dim)
                }
            }
            .scrollContentBackground(.hidden)
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("Settings")
            .onAppear { store.reloadBatteryNow() }
        }
    }

    private var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }

    private func assignedName(_ device: PairedDevice) -> String {
        store.groups.first(where: { $0.id == device.assignedGroupId })?.name ?? "No group"
    }
}
