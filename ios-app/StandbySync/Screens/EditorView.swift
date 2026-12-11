import SwiftUI

struct EditorView: View {
    @EnvironmentObject private var store: AppStore

    @State private var zoom: CGFloat = 1
    @State private var lastZoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero
    @State private var pickerPurpose: PickerPurpose?
    @State private var showGroups = false

    private enum PickerPurpose: Identifiable {
        case fill(GridCell)
        case merge

        var id: String {
            switch self {
            case .fill(let cell): return "fill-\(cell.id)"
            case .merge: return "merge"
            }
        }
    }

    var body: some View {
        Group {
            if store.activeGroup == nil {
                ContentUnavailableView(
                    "No group yet",
                    systemImage: "rectangle.grid.2x2",
                    description: Text("Create a group, then come back to fill its slots.")
                )
            } else {
                GeometryReader { geo in
                    VStack(spacing: 12) {
                        selectionBar
                            .padding(.horizontal, 16)
                            .padding(.top, 8)

                        canvas
                            .padding(.horizontal, 12)

                        zoomBar
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .background(SSTheme.bg.ignoresSafeArea())
        .navigationTitle(store.activeGroup?.name ?? "Layout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showGroups = true
                } label: {
                    Image(systemName: "square.grid.2x2")
                }
            }
        }
        .sheet(isPresented: $showGroups) { GroupsView() }
        .sheet(item: $pickerPurpose) { purpose in
            WidgetPickerView(
                title: {
                    if case .merge = purpose { return "Choose the merged widget" }
                    return "Choose a widget"
                }()
            ) { ref in
                switch purpose {
                case .fill(let cell):
                    Task { await store.assign(ref, to: cell) }
                case .merge:
                    Task { await store.mergeSelection(with: ref) }
                }
            }
        }
    }

    // MARK: - Canvas

    private var canvas: some View {
        GeometryReader { geo in
            let group = store.activeGroup
            let aspect = BoardLayout.aspect(
                cols: group?.cols ?? 6,
                rows: group?.rows ?? 3
            )
            let width = geo.size.width
            let height = min(geo.size.height, width / aspect)

            ZStack {
                Color.clear

                if let group {
                    StandbyBoard(
                        group: group,
                        cells: store.cells,
                        battery: store.battery,
                        showsPlaceholders: true,
                        selected: store.selection
                    ) { cell in
                        toggle(cell)
                    }
                    .frame(width: width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(SSTheme.line, lineWidth: 1)
                    )
                    .scaleEffect(zoom)
                    .offset(pan)
                    .gesture(panGesture)
                    .simultaneousGesture(zoomGesture)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                zoom = min(4, max(1, lastZoom * value))
                if zoom == 1 { pan = .zero }
            }
            .onEnded { _ in
                lastZoom = zoom
                if zoom <= 1 {
                    zoom = 1
                    pan = .zero
                    lastPan = .zero
                }
            }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard zoom > 1 else { return }
                pan = CGSize(
                    width: lastPan.width + value.translation.width,
                    height: lastPan.height + value.translation.height
                )
            }
            .onEnded { _ in
                if zoom > 1 {
                    lastPan = pan
                } else {
                    pan = .zero
                    lastPan = .zero
                }
            }
    }

    private func toggle(_ cell: GridCell) {
        if store.selection.contains(cell.id) {
            store.selection.remove(cell.id)
        } else {
            store.selection.insert(cell.id)
        }
    }

    private var selectedCell: GridCell? {
        guard store.selection.count == 1, let id = store.selection.first else { return nil }
        return store.cells.first { $0.id == id }
    }

    // MARK: - Bars

    private var selectionBar: some View {
        HStack(spacing: 10) {
            if let cell = selectedCell {
                Text("\(cell.r + 1)·\(cell.c + 1)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(SSTheme.accent)

                if cell.widget == nil {
                    Button("Fill") { pickerPurpose = .fill(cell) }
                        .buttonStyle(.borderedProminent)
                        .tint(SSTheme.accent)
                        .foregroundStyle(.black)
                } else {
                    Button("Replace") { pickerPurpose = .fill(cell) }
                        .buttonStyle(.bordered)
                        .tint(SSTheme.dim)
                    Button("Clear", role: .destructive) {
                        Task { await store.clear(cell) }
                    }
                    .buttonStyle(.bordered)
                    .tint(SSTheme.warn)
                }

                if cell.spanW > 1 || cell.spanH > 1 {
                    Button("Unmerge") { unmerge(cell) }
                        .buttonStyle(.bordered)
                        .tint(SSTheme.accent)
                }

                Spacer()

                Button("Deselect") { store.selection = [] }
                    .font(.caption)
                    .foregroundStyle(SSTheme.faint)
            } else if store.selection.count > 1 {
                Text("\(store.selection.count) slots selected")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(SSTheme.text)

                Button("Merge") { pickerPurpose = .merge }
                    .buttonStyle(.borderedProminent)
                    .tint(SSTheme.accent)
                    .foregroundStyle(.black)
                    .disabled(!store.selectionIsRectangle())

                if !store.selectionIsRectangle() {
                    Text("Select a rectangle")
                        .font(.caption)
                        .foregroundStyle(SSTheme.warn)
                }

                Spacer()

                Button("Cancel") { store.selection = [] }
                    .font(.caption)
                    .foregroundStyle(SSTheme.faint)
            } else {
                Text("Tap slots to select · pinch to zoom")
                    .font(.caption)
                    .foregroundStyle(SSTheme.faint)
                Spacer()
            }
        }
        .frame(minHeight: 34)
        .animation(.easeInOut(duration: 0.15), value: store.selection)
    }

    private var zoomBar: some View {
        HStack(spacing: 16) {
            Button {
                zoom = max(1, zoom - 0.5)
                lastZoom = zoom
                if zoom == 1 { pan = .zero; lastPan = .zero }
            } label: {
                Image(systemName: "minus.magnifyingglass")
            }
            .disabled(zoom <= 1)

            Text("\(Int((zoom * 100).rounded()))%")
                .font(.caption.monospacedDigit())
                .foregroundStyle(SSTheme.dim)
                .frame(width: 46)

            Button {
                zoom = min(4, zoom + 0.5)
                lastZoom = zoom
            } label: {
                Image(systemName: "plus.magnifyingglass")
            }
            .disabled(zoom >= 4)

            Spacer()

            Button("Reset") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    zoom = 1
                    lastZoom = 1
                    pan = .zero
                    lastPan = .zero
                }
            }
            .font(.caption)
            .disabled(zoom == 1 && pan == .zero)
        }
        .font(.title3)
        .foregroundStyle(SSTheme.dim)
    }

    private func unmerge(_ cell: GridCell) {
        let widget: WidgetRef
        if let existing = cell.widget {
            widget = existing
        } else {
            let builtin = BuiltinPacks.clock.widgets[0]
            widget = WidgetRef(
                pack: BuiltinPacks.clock.packKey,
                widget: builtin.id,
                name: builtin.name,
                config: nil,
                layers: builtin.layers
            )
        }
        Task { await store.unmerge(cell, with: widget) }
    }
}
