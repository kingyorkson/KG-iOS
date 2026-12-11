import Foundation
import SwiftUI
import UIKit

enum AirPlaySetting: String, CaseIterable, Identifiable {
    case ask, allow, deny
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ask: return "Ask"
        case .allow: return "Always allow"
        case .deny: return "Never"
        }
    }
    var detail: String {
        switch self {
        case .ask: return "Send a notification with Accept and Deny when a TV connects."
        case .allow: return "Show Standby Mode on the TV as soon as AirPlay connects."
        case .deny: return "Ignore external displays and keep normal mirroring."
        }
    }
}

struct DiscoveredRoku: Identifiable, Hashable {
    var id: String { serial.isEmpty ? ip : serial }
    var ip: String
    var name: String
    var model: String
    var serial: String
}

@MainActor
final class AppStore: ObservableObject {
    static let shared = AppStore()

    private let api = SupabaseClient.shared
    private let defaults = UserDefaults.standard

    @Published var groups: [StandbyGroup] = []
    @Published var devices: [PairedDevice] = []
    @Published var activeGroupId: UUID?
    @Published var cells: [GridCell] = []
    @Published var selection: Set<UUID> = []
    @Published var library: [WidgetPack] = BuiltinPacks.all
    @Published var battery: [BatteryReport] = []

    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var toast: String?

    @Published var zoom: CGFloat = 1
    @Published var pan: CGSize = .zero

    @Published var pairingRequests: [PairingRequest] = []
    @Published var pairingRequestsError: String?

    @Published var airplaySetting: AirPlaySetting {
        didSet { defaults.set(airplaySetting.rawValue, forKey: "ss.airplay") }
    }
    @Published var externalActive = false
    @Published var externalApproved = false
    @Published var pendingExternalPrompt = false
    @Published var pendingGroupChoice: PairedDevice?

    private var didBootstrap = false
    private var batteryTask: Task<Void, Never>?

    private init() {
        airplaySetting = AirPlaySetting(rawValue: defaults.string(forKey: "ss.airplay") ?? "") ?? .ask
        if let raw = defaults.string(forKey: "ss.activeGroup"), let id = UUID(uuidString: raw) {
            activeGroupId = id
        }
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        await reloadAll()
        startBatteryLoop()
    }

    func reloadAll() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await api.ensureSignedIn()
            async let devs: [PairedDevice] = api.select("devices", query: "select=*&order=created_at.asc")
            async let grps: [StandbyGroup] = api.select("standby_groups", query: "select=*&order=sort_order.asc")
            devices = try await devs
            groups = try await grps
            if activeGroupId == nil || !groups.contains(where: { $0.id == activeGroupId }) {
                activeGroupId = groups.first?.id
                if let id = activeGroupId {
                    defaults.set(id.uuidString, forKey: "ss.activeGroup")
                }
            }
            await loadCells()
            await loadPacks()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var activeGroup: StandbyGroup? {
        groups.first { $0.id == activeGroupId }
    }

    // MARK: - Groups

    func loadCells() async {
        guard let gid = activeGroupId else { cells = []; return }
        do {
            cells = try await api.select("grid_cells", query: "group_id=eq.\(gid)&select=*&order=r.asc,c.asc")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createGroup(name: String, cols: Int = 6, rows: Int = 3) async {
        do {
            let inserted: [StandbyGroup] = try await api.insert("standby_groups", values: [
                "name": name,
                "cols": cols,
                "rows": rows,
                "gap": 12,
                "theme": ["bg": "#0B1220", "fg": "#E8EEF8"]
            ])
            guard let group = inserted.first else { return }
            groups.append(group)
            try await ensureCells(for: group)
            selectGroup(group.id)
            await assignIfPossible()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func ensureCells(for group: StandbyGroup) async throws {
        let existing: [GridCell] = try await api.select("grid_cells", query: "group_id=eq.\(group.id)&select=*")
        var present = Set(existing.map { "\($0.r):\($0.c)" })
        var rows: [[String: Any]] = []
        for r in 0..<group.rows {
            for c in 0..<group.cols where !present.contains("\(r):\(c)") {
                rows.append(["group_id": group.id.uuidString, "r": r, "c": c])
                present.insert("\(r):\(c)")
            }
        }
        if !rows.isEmpty {
            let _: [GridCell] = try await api.insertMany("grid_cells", values: rows)
        }
    }

    func selectGroup(_ id: UUID) {
        activeGroupId = id
        defaults.set(id.uuidString, forKey: "ss.activeGroup")
        selection = []
        Task { await loadCells() }
    }

    func renameGroup(_ group: StandbyGroup, to name: String) async {
        do {
            let _: [StandbyGroup] = try await api.update("standby_groups", query: "id=eq.\(group.id)", values: ["name": name])
            if let i = groups.firstIndex(where: { $0.id == group.id }) { groups[i].name = name }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func deleteGroup(_ group: StandbyGroup) async {
        do {
            try await api.delete("standby_groups", query: "id=eq.\(group.id)")
            groups.removeAll { $0.id == group.id }
            for i in devices.indices where devices[i].assignedGroupId == group.id {
                devices[i].assignedGroupId = nil
            }
            if activeGroupId == group.id {
                if let first = groups.first { selectGroup(first.id) } else { activeGroupId = nil; cells = [] }
            }
            await assignIfPossible()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Slots

    func cell(at r: Int, _ c: Int) -> GridCell? {
        cells.first { $0.r == r && $0.c == c }
    }

    func assign(_ widget: WidgetRef, to cell: GridCell) async {
        do {
            let payload = try encodeObject(widget)
            let _: [GridCell] = try await api.update("grid_cells", query: "id=eq.\(cell.id)", values: ["widget": payload])
            await loadCells()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clear(_ cell: GridCell) async {
        do {
            let _: [GridCell] = try await api.update("grid_cells", query: "id=eq.\(cell.id)", values: ["widget": NSNull()])
            await loadCells()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// True when the selected slots form a filled rectangle.
    func selectionIsRectangle() -> Bool {
        let picked = cells.filter { selection.contains($0.id) && $0.isVisible }
        guard picked.count >= 2 else { return false }
        let minR = picked.map(\.r).min()!, maxR = picked.map(\.r).max()!
        let minC = picked.map(\.c).min()!, maxC = picked.map(\.c).max()!
        return (maxR - minR + 1) * (maxC - minC + 1) == picked.count
    }

    func mergeSelection(with widget: WidgetRef) async {
        guard let gid = activeGroupId, selectionIsRectangle() else { return }
        do {
            let payload = try encodeObject(widget)
            try await api.rpcVoid("merge_cells", [
                "p_group": gid.uuidString,
                "p_cells": selection.map(\.uuidString),
                "p_widget": payload
            ])
            selection = []
            await loadCells()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func unmerge(_ cell: GridCell, with widget: WidgetRef) async {
        do {
            let payload = try encodeObject(widget)
            try await api.rpcVoid("unmerge_cell", [
                "p_anchor": cell.id.uuidString,
                "p_widget": payload
            ])
            await loadCells()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Devices

    /// TVs that have registered and are waiting for a PIN. Polled while the
    /// Add device sheet is open; the Roku heartbeats device_state() every 10s.
    func refreshPairingRequests() async {
        do {
            let found: [PairingRequest] = try await api.rpc("pending_pairing_requests")
            pairingRequests = found
            pairingRequestsError = nil
        } catch {
            pairingRequestsError = error.localizedDescription
        }
    }

    /// Completes the second step of the Add device flow with the PIN shown on
    /// the TV. The device id is sent too, so a code from one TV cannot claim
    /// another waiting TV.
    func pair(request: PairingRequest, code: String) async -> Bool {
        errorMessage = nil
        do {
            try await api.rpcVoid("claim_pairing_request", [
                "p_device": request.deviceId.uuidString,
                "p_code": code
            ])
            pairingRequests.removeAll { $0.deviceId == request.deviceId }
            await reloadAll()
            toast = "\(request.deviceName) is ready"
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Called after the PIN sheet closes so the group chooser is not presented
    /// while the sheet is still dismissing.
    func finalizePairing() async {
        await assignIfPossible()
    }

    func pair(code: String) async {
        errorMessage = nil
        do {
            try await api.rpcVoid("claim_pairing_code", ["p_code": code])
            await reloadAll()
            await refreshLanIPs()
            await assignIfPossible()
            toast = "Device paired"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func assignIfPossible() async {
        if groups.count == 1, let group = groups.first {
            for device in devices where device.assignedGroupId == nil {
                await assign(device: device, group: group)
            }
            pendingGroupChoice = nil
            return
        }
        if groups.count > 1, let unassigned = devices.first(where: { $0.assignedGroupId == nil }) {
            pendingGroupChoice = unassigned
        }
    }

    func refreshLanIPs() async {
        let found = await RokuDiscovery.scan()
        guard !found.isEmpty else { return }
        for roku in found {
            guard let device = devices.first(where: { $0.serial == roku.serial }) else { continue }
            if device.lanIp != roku.ip {
                await setLanIP(device, ip: roku.ip)
            }
        }
    }

    private func setLanIP(_ device: PairedDevice, ip: String) async {
        do {
            let _: [PairedDevice] = try await api.update("devices", query: "id=eq.\(device.id)",
                                                        values: ["lan_ip": ip])
            if let i = devices.firstIndex(where: { $0.id == device.id }) {
                devices[i].lanIp = ip
            }
        } catch {
            // Not fatal: battery sync simply waits for the next successful update.
        }
    }

    func assign(device: PairedDevice, group: StandbyGroup?) async {
        do {
            let _: [PairedDevice] = try await api.update("devices", query: "id=eq.\(device.id)",
                                                        values: ["assigned_group_id": jsonValue(group?.id.uuidString)])
            if let i = devices.firstIndex(where: { $0.id == device.id }) {
                devices[i].assignedGroupId = group?.id
            }
            if pendingGroupChoice?.id == device.id {
                pendingGroupChoice = nil
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func unpair(_ device: PairedDevice) async {
        do {
            try await api.delete("devices", query: "id=eq.\(device.id)")
            devices.removeAll { $0.id == device.id }
            if pendingGroupChoice?.id == device.id {
                pendingGroupChoice = nil
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Packs

    func loadPacks() async {
        do {
            let remote: [WidgetPack] = try await api.select("widget_packs", query: "select=*&order=installed_at.asc")
            var merged = BuiltinPacks.all
            for pack in remote where !merged.contains(where: { $0.packKey == pack.packKey }) {
                merged.append(pack)
            }
            library = merged
        } catch {
            library = BuiltinPacks.all
        }
    }

    func savePack(_ definition: PackDefinition) async throws {
        let body = try JSONSerialization.jsonObject(with: SupabaseClient.encoder.encode(definition)) as? [String: Any] ?? [:]
        // Replacing a pack with the same key is an upsert in spirit; the unique
        // index is partial, so delete first instead of relying on on_conflict.
        try? await api.delete("widget_packs", query: "pack_key=eq.\(definition.packKey)")
        let _: [WidgetPack] = try await api.insert("widget_packs", values: [
            "pack_key": definition.packKey,
            "name": definition.name,
            "version": definition.version ?? "1.0.0",
            "author": definition.author ?? "",
            "description": definition.description ?? "",
            "definition": body
        ])
        await loadPacks()
    }

    func handleIncomingFile(_ url: URL) async {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let definition = try JSONDecoder().decode(PackDefinition.self, from: data)
            try await savePack(definition)
            toast = "Added \(definition.name)"
        } catch {
            errorMessage = "Could not open that pack: \(error.localizedDescription)"
        }
    }

    /// Routes custom URLs. `standbysync://battery?level=87&label=iPhone` lets a
    /// Shortcuts automation send an exact reading, which is useful because iOS
    /// otherwise rounds battery levels to the nearest 5%.
    func handleURL(_ url: URL) async {
        guard url.scheme == "standbysync" else {
            await handleIncomingFile(url)
            return
        }

        if url.host == "battery" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let raw = items.first(where: { $0.name == "level" })?.value ?? ""
            guard let parsed = Int(raw) else {
                errorMessage = "Battery link is missing a level."
                return
            }
            let level = max(0, min(100, parsed))
            let label = items.first(where: { $0.name == "label" })?.value ?? "iPhone"
            let kind = items.first(where: { $0.name == "kind" })?.value ?? "phone"
            let report = BatteryReport(
                id: nil,
                label: label,
                kind: kind,
                controllerType: nil,
                level: level,
                charging: false,
                reportedAt: nil,
                age: 0
            )
            battery = [report]
            do {
                try await api.upsert("battery_reports", onConflict: "owner_id,label", values: [
                    "label": label,
                    "kind": kind,
                    "controller_type": NSNull(),
                    "level": level,
                    "charging": false
                ])
                toast = "Battery sent"
            } catch {
                errorMessage = error.localizedDescription
            }
            return
        }

        if url.host == "pair", let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value {
            await pair(code: code)
        }
    }

    // MARK: - Battery

    private func startBatteryLoop() {
        BatteryService.shared.start()
        batteryTask?.cancel()
        batteryTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.pushBatteryIfHome()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    func pushBatteryIfHome() async {
        let samples = BatteryService.shared.snapshot()
        battery = reports(from: samples)

        let candidates = devices.filter { $0.lanIp != nil }
        guard !candidates.isEmpty else { return }

        var reachable: PairedDevice?
        for device in candidates {
            if let ip = device.lanIp, await RokuDiscovery.isReachable(ip: ip) {
                reachable = device
                break
            }
        }
        guard reachable != nil else { return }

        for sample in samples {
            try? await api.upsert("battery_reports", onConflict: "owner_id,label", values: [
                "label": sample.label,
                "kind": sample.kind,
                "controller_type": jsonValue(sample.controllerType),
                "level": sample.level,
                "charging": sample.charging
            ])
        }
    }

    func reloadBatteryNow() {
        battery = reports(from: BatteryService.shared.snapshot())
    }

    private func reports(from samples: [BatteryService.Sample]) -> [BatteryReport] {
        samples.map {
            BatteryReport(
                id: nil,
                label: $0.label,
                kind: $0.kind,
                controllerType: $0.controllerType,
                level: $0.level,
                charging: $0.charging,
                reportedAt: nil,
                age: 0
            )
        }
    }

    // MARK: - External display

    func externalDisplayDidConnect() {
        externalActive = true
        switch airplaySetting {
        case .allow:
            pendingExternalPrompt = false
            externalApproved = true
        case .ask:
            pendingExternalPrompt = true
            externalApproved = false
            AirPlayPrompt.shared.prompt(groupName: activeGroup?.name ?? "Standby Mode")
        case .deny:
            pendingExternalPrompt = false
            externalApproved = false
        }
    }

    func externalDisplayDidDisconnect() {
        externalActive = false
        externalApproved = false
        pendingExternalPrompt = false
        AirPlayPrompt.shared.finish()
    }

    func acceptExternal() {
        pendingExternalPrompt = false
        externalApproved = true
        AirPlayPrompt.shared.finish()
        toast = "Standby Mode on the TV"
    }

    func denyExternal() {
        pendingExternalPrompt = false
        externalApproved = false
        AirPlayPrompt.shared.finish()
    }

    // MARK: - Helpers

    private func encodeObject<T: Encodable>(_ value: T) throws -> Any {
        let data = try SupabaseClient.encoder.encode(value)
        return try JSONSerialization.jsonObject(with: data)
    }

    /// JSON has an explicit null; `String?` cannot be bridged by `??` alone.
    private func jsonValue(_ value: String?) -> Any {
        if let value { return value }
        return NSNull()
    }
}
