import SwiftUI
import UIKit

/// Renders the active group. Used by the in-app preview, the layout editor and
/// the AirPlay external display.
struct StandbyBoard: View {
    let group: StandbyGroup
    let cells: [GridCell]
    var battery: [BatteryReport] = []
    var showsPlaceholders = false
    var selected: Set<UUID> = []
    var onTapCell: ((GridCell) -> Void)? = nil

    private var visibleCells: [GridCell] {
        cells
            .filter { $0.isVisible }
            .sorted { ($0.r, $0.c) < ($1.r, $1.c) }
    }

    var body: some View {
        GeometryReader { geo in
            let layout = BoardLayout(
                size: geo.size,
                cols: group.cols,
                rows: group.rows,
                gap: CGFloat(group.gap)
            )

            ZStack(alignment: .topLeading) {
                group.backgroundColor

                ForEach(visibleCells) { cell in
                    let frame = layout.frame(r: cell.r, c: cell.c, spanW: cell.spanW, spanH: cell.spanH)
                    slot(cell)
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
    }

    @ViewBuilder
    private func slot(_ cell: GridCell) -> some View {
        ZStack {
            if let widget = cell.widget {
                WidgetCanvas(widget: widget, battery: battery, groupName: group.name)
            } else if showsPlaceholders {
                placeholder(cell)
            } else {
                Color.clear
            }

            if selected.contains(cell.id) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(SSTheme.accent, lineWidth: 3)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(SSTheme.accent.opacity(0.12))
                    )
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onTapCell?(cell)
        }
    }

    private func placeholder(_ cell: GridCell) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(SSTheme.card.opacity(0.5))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(SSTheme.line, style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
            )
            .overlay(
                Text("\(cell.r + 1)·\(cell.c + 1)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(SSTheme.faint)
            )
    }
}

/// Full-screen version for the external display / TV.
struct ExternalDisplayView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if store.externalApproved, let group = store.activeGroup {
                StandbyBoard(
                    group: group,
                    cells: store.cells,
                    battery: store.battery,
                    showsPlaceholders: false
                )
                .ignoresSafeArea()
            } else if store.airplaySetting == .deny {
                message("Standby Mode is off for external displays",
                        detail: "Turn it back on in Settings › External display.")
            } else if store.pendingExternalPrompt {
                message("Waiting for your approval",
                        detail: "Accept the Standby Mode prompt on your \(UIDevice.current.model).")
            } else if store.activeGroup == nil {
                message("No group selected",
                        detail: "Create a group in the StandbySync app first.")
            } else {
                message("StandbySync", detail: "Connecting…")
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private func message(_ title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.system(size: 52, weight: .semibold, design: .rounded))
                .foregroundStyle(SSTheme.text)
            Text(detail)
                .font(.system(size: 26, weight: .regular, design: .rounded))
                .foregroundStyle(SSTheme.dim)
                .multilineTextAlignment(.center)
        }
        .padding(60)
    }
}
