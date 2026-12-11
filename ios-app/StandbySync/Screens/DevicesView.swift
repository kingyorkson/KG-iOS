import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showPairing = false

    var body: some View {
        NavigationStack {
            List {
                if store.devices.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("No TVs paired yet")
                                .font(.headline)
                                .foregroundStyle(SSTheme.text)
                            Text("Start the StandbySync channel on your Roku, then tap Add device. StandbySync finds the TV on your Wi-Fi and pairs it in one tap.")
                                .font(.subheadline)
                                .foregroundStyle(SSTheme.dim)
                        }
                        .padding(.vertical, 6)
                        .listRowBackground(SSTheme.card.opacity(0.35))
                    }
                } else {
                    Section("Paired devices") {
                        ForEach(store.devices) { device in
                            row(device)
                        }
                    }
                }

                Section {
                    Button {
                        showPairing = true
                    } label: {
                        Label("Add device", systemImage: "plus.circle.fill")
                            .font(.body.weight(.medium))
                            .foregroundStyle(SSTheme.accent)
                    }
                    .listRowBackground(SSTheme.card.opacity(0.35))
                }

                Section("Assigning groups") {
                    Text("One group is assigned automatically to every new TV. With two or more groups, StandbySync asks which one to show.")
                        .font(.footnote)
                        .foregroundStyle(SSTheme.dim)
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("My Devices")
            .sheet(isPresented: $showPairing) {
                PairingView()
            }
            .sheet(item: $store.pendingGroupChoice) { device in
                GroupChoiceView(device: device)
            }
            .refreshable {
                await store.reloadAll()
                await store.refreshLanIPs()
            }
        }
    }

    private func row(_ device: PairedDevice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle()
                    .fill(device.isOnline ? SSTheme.ok : SSTheme.faint)
                    .frame(width: 8, height: 8)
                Text(device.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(SSTheme.text)
                Spacer()
                Text(device.isOnline ? "Online" : "Offline")
                    .font(.caption2)
                    .foregroundStyle(device.isOnline ? SSTheme.ok : SSTheme.faint)
            }

            HStack(spacing: 8) {
                if let model = device.model, !model.isEmpty {
                    Text(model)
                }
                if let room = device.roomCode {
                    Text("Room \(room)")
                }
                Spacer()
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
                    HStack(spacing: 4) {
                        Text(assignedName(device))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SSTheme.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(SSTheme.bg.opacity(0.7), in: Capsule())
                }
            }
            .font(.caption)
            .foregroundStyle(SSTheme.faint)
        }
        .padding(.vertical, 2)
        .listRowBackground(SSTheme.card.opacity(0.35))
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                Task { await store.unpair(device) }
            } label: {
                Label("Unpair", systemImage: "xmark.circle")
            }
        }
    }

    private func assignedName(_ device: PairedDevice) -> String {
        store.groups.first(where: { $0.id == device.assignedGroupId })?.name ?? "No group"
    }
}

struct GroupChoiceView: View {
    let device: PairedDevice

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.groups) { group in
                        Button {
                            Task {
                                await store.assign(device: device, group: group)
                                dismiss()
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(group.name)
                                        .foregroundStyle(SSTheme.text)
                                    Text("\(group.cols) × \(group.rows)")
                                        .font(.caption)
                                        .foregroundStyle(SSTheme.faint)
                                }
                                Spacer()
                                if device.assignedGroupId == group.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(SSTheme.accent)
                                }
                            }
                        }
                        .listRowBackground(SSTheme.card.opacity(0.35))
                    }
                } header: {
                    Text("Which group should \(device.name) show?")
                } footer: {
                    Text("You can change this any time in My Devices.")
                        .font(.caption)
                }
            }
            .scrollContentBackground(.hidden)
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("Choose a group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Later") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct PairingView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var code = ""
    @State private var pairingId: String?
    @State private var pairingCode = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.isScanning {
                        HStack(spacing: 10) {
                            ProgressView().tint(SSTheme.accent)
                            Text("Looking for Roku TVs…")
                                .font(.subheadline)
                                .foregroundStyle(SSTheme.dim)
                        }
                        .listRowBackground(SSTheme.card.opacity(0.35))
                    } else if store.discovered.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("No TV found yet")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(SSTheme.text)
                            Text("Open the StandbySync channel on the TV, keep it on the pairing screen, and make sure the phone and TV are on the same Wi-Fi.")
                                .font(.caption)
                                .foregroundStyle(SSTheme.dim)
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(SSTheme.card.opacity(0.35))
                    } else {
                        ForEach(store.discovered) { roku in
                            Button {
                                Task { await pair(roku) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "tv")
                                        .font(.title3)
                                        .foregroundStyle(SSTheme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(roku.name)
                                            .foregroundStyle(SSTheme.text)
                                        Text("\(roku.model) · \(roku.ip)")
                                            .font(.caption)
                                            .foregroundStyle(SSTheme.faint)
                                    }
                                    Spacer()
                                    if pairingId == roku.id {
                                        ProgressView().tint(SSTheme.accent)
                                    } else {
                                        Text("Pair")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(SSTheme.accent)
                                    }
                                }
                            }
                            .listRowBackground(SSTheme.card.opacity(0.35))
                        }
                    }
                } header: {
                    Text("Nearby Rokus")
                } footer: {
                    Text("One-tap pairing reads the TV's serial on your local network, so the TV must be showing the StandbySync channel.")
                        .font(.caption)
                }

                Section {
                    Button {
                        Task { await store.scanForRokus() }
                    } label: {
                        Label("Scan again", systemImage: "arrow.clockwise")
                            .foregroundStyle(SSTheme.accent)
                    }
                    .disabled(store.isScanning)
                    .listRowBackground(SSTheme.card.opacity(0.35))
                }

                Section {
                    TextField("6-digit code", text: $code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .onChange(of: code) { _, value in
                            code = String(value.filter(\.isNumber).prefix(6))
                        }
                    Button {
                        Task { await pairWithCode() }
                    } label: {
                        HStack {
                            Text("Pair with code")
                            Spacer()
                            if pairingCode { ProgressView().tint(SSTheme.accent) }
                        }
                        .foregroundStyle(code.count == 6 ? SSTheme.accent : SSTheme.faint)
                    }
                    .disabled(code.count != 6 || pairingCode)
                    .listRowBackground(SSTheme.card.opacity(0.35))
                } header: {
                    Text("Pairing code")
                } footer: {
                    Text("The code is shown on the TV. It expires after ten minutes.")
                        .font(.caption)
                }
            }
            .scrollContentBackground(.hidden)
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("Add device")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                if store.discovered.isEmpty {
                    await store.scanForRokus()
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func pair(_ roku: DiscoveredRoku) async {
        pairingId = roku.id
        await store.pair(roku)
        pairingId = nil
        if store.errorMessage == nil { dismiss() }
    }

    private func pairWithCode() async {
        pairingCode = true
        await store.pair(code: code)
        pairingCode = false
        if store.errorMessage == nil { dismiss() }
    }
}
