import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showGroups = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if store.pendingExternalPrompt {
                        externalPrompt
                    }

                    if let group = store.activeGroup {
                        boardCard(group)
                        stats(group)
                        actions(group)
                    } else {
                        emptyState
                    }

                    deviceCard
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("StandbySync")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showGroups = true
                    } label: {
                        Image(systemName: "square.grid.2x2")
                    }
                    .accessibilityLabel("Groups")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        EditorView()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Edit layout")
                }
            }
            .sheet(isPresented: $showGroups) {
                GroupsView()
            }
            .refreshable {
                await store.reloadAll()
            }
            .overlay {
                if store.isLoading && store.groups.isEmpty {
                    ProgressView()
                        .tint(SSTheme.accent)
                }
            }
        }
    }

    // MARK: - Card

    private func boardCard(_ group: StandbyGroup) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(SSTheme.text)
                Spacer()
                liveBadge(for: group)
            }

            StandbyBoard(
                group: group,
                cells: store.cells,
                battery: store.battery,
                showsPlaceholders: true
            )
            .aspectRatio(BoardLayout.aspect(cols: group.cols, rows: group.rows), contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(SSTheme.line.opacity(0.8), lineWidth: 1)
            )

            HStack(spacing: 14) {
                Label("\(group.cols) × \(group.rows)", systemImage: "square.grid.3x3")
                Label("\(filledCount) filled", systemImage: "paintbrush")
                if mergedCount > 0 {
                    Label("\(mergedCount) merged", systemImage: "arrow.triangle.merge")
                }
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(SSTheme.faint)
        }
        .padding(16)
        .background(SSTheme.card.opacity(0.55), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(SSTheme.line.opacity(0.6), lineWidth: 1)
        )
    }

    private func liveBadge(for group: StandbyGroup) -> some View {
        let assigned = store.devices.filter { $0.assignedGroupId == group.id }
        let online = assigned.contains { $0.isOnline }
        return HStack(spacing: 6) {
            Circle()
                .fill(online ? SSTheme.ok : (assigned.isEmpty ? SSTheme.faint : SSTheme.accent))
                .frame(width: 7, height: 7)
            Text(online ? "Live on TV" : (assigned.isEmpty ? "No TV" : "TV offline"))
                .font(.caption2.weight(.medium))
                .foregroundStyle(online ? SSTheme.ok : SSTheme.dim)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(SSTheme.bg.opacity(0.6), in: Capsule())
    }

    private var filledCount: Int {
        store.cells.filter { $0.widget != nil && $0.isVisible }.count
    }

    private var mergedCount: Int {
        store.cells.filter { $0.spanW > 1 || $0.spanH > 1 }.count
    }

    private func stats(_ group: StandbyGroup) -> some View {
        let total = store.cells.filter { $0.isVisible }.count
        let filled = filledCount
        return HStack(spacing: 12) {
            statCard(value: "\(filled)", label: "Widgets", tint: SSTheme.text)
            statCard(value: "\(max(0, total - filled))", label: "Empty slots", tint: SSTheme.dim)
            statCard(value: "\(mergedCount)", label: "Merged", tint: SSTheme.accent)
        }
    }

    private func statCard(value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.caption2)
                .foregroundStyle(SSTheme.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(SSTheme.card.opacity(0.4), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func actions(_ group: StandbyGroup) -> some View {
        VStack(spacing: 10) {
            NavigationLink {
                EditorView()
            } label: {
                Label("Edit this layout", systemImage: "slider.horizontal.3")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(SSTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(.black)
            }

            HStack(spacing: 10) {
                Button {
                    showGroups = true
                } label: {
                    Label("Groups", systemImage: "square.grid.2x2")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(SSTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(SSTheme.text)
                }

                NavigationLink {
                    EditorView()
                } label: {
                    Label("Slots", systemImage: "square.dashed")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(SSTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(SSTheme.text)
                }
            }
            .font(.subheadline.weight(.medium))
        }
    }

    private var externalPrompt: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("A display is connected", systemImage: "airplayvideo")
                .font(.headline)
                .foregroundStyle(SSTheme.text)
            Text("Show “\(store.activeGroup?.name ?? "Standby Mode")” on it?")
                .font(.subheadline)
                .foregroundStyle(SSTheme.dim)
            HStack(spacing: 10) {
                Button("Accept") { store.acceptExternal() }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(SSTheme.ok, in: Capsule())
                    .foregroundStyle(.black)
                Button("Deny") { store.denyExternal() }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(SSTheme.card, in: Capsule())
                    .foregroundStyle(SSTheme.text)
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(16)
        .background(SSTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(SSTheme.accent.opacity(0.5), lineWidth: 1)
        )
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("TVs", systemImage: "tv")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SSTheme.text)
                Spacer()
                Text(store.devices.isEmpty ? "None paired" : "\(store.devices.count) paired")
                    .font(.caption)
                    .foregroundStyle(SSTheme.faint)
            }

            if store.devices.isEmpty {
                Text("Pair a Roku in Devices › Add device. The TV shows a code, or StandbySync finds it on your Wi-Fi.")
                    .font(.footnote)
                    .foregroundStyle(SSTheme.dim)
            } else {
                ForEach(store.devices) { device in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(device.isOnline ? SSTheme.ok : SSTheme.faint)
                            .frame(width: 8, height: 8)
                        Text(device.name)
                            .font(.subheadline)
                            .foregroundStyle(SSTheme.text)
                        Spacer()
                        if let group = store.groups.first(where: { $0.id == device.assignedGroupId }) {
                            Text(group.name)
                                .font(.caption)
                                .foregroundStyle(SSTheme.dim)
                        } else {
                            Text("No group")
                                .font(.caption)
                                .foregroundStyle(SSTheme.warn)
                        }
                    }
                    if device.id != store.devices.last?.id {
                        Divider().overlay(SSTheme.line.opacity(0.5))
                    }
                }
            }
        }
        .padding(16)
        .background(SSTheme.card.opacity(0.35), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "rectangle.grid.2x2")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(SSTheme.accent)
            Text("Build your first Standby group")
                .font(.title2.weight(.semibold))
                .foregroundStyle(SSTheme.text)
            Text("A group is a 6 × 3 grid of widgets. Fill it with clocks, battery readouts and your own packs, then pick which TV shows it.")
                .font(.subheadline)
                .foregroundStyle(SSTheme.dim)
            Button {
                showGroups = true
            } label: {
                Label("Create a group", systemImage: "plus")
                    .font(.headline)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(SSTheme.accent, in: Capsule())
                    .foregroundStyle(.black)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SSTheme.card.opacity(0.4), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
