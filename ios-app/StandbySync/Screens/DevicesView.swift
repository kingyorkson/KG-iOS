import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showPairing = false
    @State private var didPair = false

    var body: some View {
        NavigationStack {
            List {
                if store.devices.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("No TVs paired yet")
                                .font(.headline)
                                .foregroundStyle(SSTheme.text)
                            Text("Start the StandbySync channel on your Roku. It appears here as a pairing request, then you enter the PIN shown on the TV.")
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
            .sheet(isPresented: $showPairing, onDismiss: {
                guard didPair else { return }
                didPair = false
                Task { await store.finalizePairing() }
            }) {
                AddDeviceSheet {
                    didPair = true
                    showPairing = false
                }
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

/// The Add device flow: step 1 lists live pairing requests, step 2 asks for the
/// PIN shown on the chosen TV. The second step is pushed inside the same sheet,
/// so the request list slides away like a closed menu and Back returns to it.
struct AddDeviceSheet: View {
    var onPaired: () -> Void

    @State private var path: [PairingRequest] = []

    var body: some View {
        NavigationStack(path: $path) {
            PairingRequestList { request in
                path.append(request)
            }
            .navigationDestination(for: PairingRequest.self) { request in
                PairingPinView(request: request, onPaired: onPaired)
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// Step 1 of Add device: live list of TVs that have registered and are waiting
/// for a PIN. The list refreshes every three seconds while the sheet is open.
struct PairingRequestList: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var onSelect: (PairingRequest) -> Void

    @State private var didLoad = false

    var body: some View {
        List {
            Section {
                if store.pairingRequests.isEmpty {
                    HStack(alignment: .top, spacing: 12) {
                        ProgressView()
                            .tint(SSTheme.accent)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(didLoad ? "Listening for pairing requests…" : "Looking for your TV…")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(SSTheme.text)
                            Text("Open the StandbySync channel on your Roku and leave it on the pairing screen. The TV will show a six-digit PIN.")
                                .font(.caption)
                                .foregroundStyle(SSTheme.dim)
                        }
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(SSTheme.card.opacity(0.35))
                } else {
                    ForEach(store.pairingRequests) { request in
                        Button {
                            onSelect(request)
                        } label: {
                            requestRow(request)
                        }
                        .listRowBackground(SSTheme.card.opacity(0.35))
                    }
                }
            } header: {
                Text("Pairing requests")
            } footer: {
                if let error = store.pairingRequestsError {
                    Text("Can't reach StandbySync: \(error)")
                        .font(.caption)
                        .foregroundStyle(.red)
                } else {
                    Text("This list updates live. A TV only appears while the StandbySync channel is open.")
                        .font(.caption)
                }
            }

            Section {
                Button {
                    Task { await store.refreshPairingRequests() }
                } label: {
                    Label("Scan again", systemImage: "arrow.clockwise")
                        .foregroundStyle(SSTheme.accent)
                }
                .listRowBackground(SSTheme.card.opacity(0.35))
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
        .refreshable {
            await store.refreshPairingRequests()
        }
        .task {
            await poll()
        }
    }

    private func poll() async {
        await store.refreshPairingRequests()
        didLoad = true
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3))
            if Task.isCancelled { break }
            await store.refreshPairingRequests()
        }
    }

    private func requestRow(_ request: PairingRequest) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(SSTheme.accent.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: "tv")
                    .foregroundStyle(SSTheme.accent)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(request.deviceName)
                    .foregroundStyle(SSTheme.text)
                Text("Pairing request found")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SSTheme.ok)
                Text("\(request.displayModel) · \(request.seenText) · Room \(request.roomCode ?? "—")")
                    .font(.caption2)
                    .foregroundStyle(SSTheme.faint)
            }

            Spacer()

            Text("Pair")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SSTheme.accent)
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(SSTheme.faint)
        }
        .padding(.vertical, 2)
    }
}

/// Step 2 of Add device: the screen that asks for the PIN shown on the TV. It is
/// pushed after the request list, so Back returns to the other waiting TVs.
struct PairingPinView: View {
    let request: PairingRequest
    var onPaired: () -> Void

    @EnvironmentObject private var store: AppStore

    @State private var code = ""
    @State private var isConnecting = false
    @State private var error: String?
    @FocusState private var pinFocused: Bool

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(SSTheme.accent.opacity(0.15))
                            .frame(width: 46, height: 46)
                        Image(systemName: "tv")
                            .font(.title3)
                            .foregroundStyle(SSTheme.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(request.deviceName)
                            .font(.headline)
                            .foregroundStyle(SSTheme.text)
                        Text(request.displayModel)
                            .font(.caption)
                            .foregroundStyle(SSTheme.dim)
                    }
                }
                .padding(.vertical, 2)
                .listRowBackground(SSTheme.card.opacity(0.35))
            }

            Section {
                TextField("000000", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.system(size: 34, weight: .semibold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .focused($pinFocused)
                    .onChange(of: code) { _, value in
                        code = String(value.filter(\.isNumber).prefix(6))
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(SSTheme.card.opacity(0.35))

                if let error {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .listRowBackground(SSTheme.card.opacity(0.35))
                }
            } header: {
                Text("Six-digit PIN")
            } footer: {
                Text("The PIN is on your TV. If it has expired, restart the StandbySync channel to get a new one.")
                    .font(.caption)
            }

            Section {
                Button {
                    Task { await connect() }
                } label: {
                    HStack {
                        Text(isConnecting ? "Connecting…" : "Connect")
                        Spacer()
                        if isConnecting {
                            ProgressView().tint(SSTheme.accent)
                        }
                    }
                    .foregroundStyle(code.count == 6 ? SSTheme.accent : SSTheme.faint)
                }
                .disabled(code.count != 6 || isConnecting)
                .listRowBackground(SSTheme.card.opacity(0.35))
            }
        }
        .scrollContentBackground(.hidden)
        .background(SSTheme.bg.ignoresSafeArea())
        .navigationTitle("Enter PIN")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                pinFocused = true
            }
        }
    }

    private func connect() async {
        guard code.count == 6, !isConnecting else { return }
        isConnecting = true
        error = nil
        let paired = await store.pair(request: request, code: code)
        isConnecting = false
        if paired {
            onPaired()
        } else {
            error = store.errorMessage ?? "Could not pair. Check the PIN and try again."
        }
    }
}
