import SwiftUI

struct WidgetPickerView: View {
    var title: String = "Choose a widget"
    var onPick: (WidgetRef) -> Void

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var label = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Label")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SSTheme.dim)
                        TextField("Optional text for {{label}} widgets", text: $label)
                            .textFieldStyle(.plain)
                            .padding(10)
                            .background(SSTheme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    ForEach(store.library, id: \.packKey) { pack in
                        if !pack.widgets.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 6) {
                                    Text(pack.name)
                                        .font(.headline)
                                        .foregroundStyle(SSTheme.text)
                                    if pack.author == "King Glance" {
                                        Text("Built-in")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(SSTheme.faint)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(SSTheme.card, in: Capsule())
                                    }
                                    Spacer()
                                }

                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 132), spacing: 10)],
                                    spacing: 10
                                ) {
                                    ForEach(pack.widgets, id: \.id) { widget in
                                        Button {
                                            onPick(ref(pack: pack, widget: widget))
                                            dismiss()
                                        } label: {
                                            VStack(alignment: .leading, spacing: 6) {
                                                WidgetCanvas(widget: ref(pack: pack, widget: widget), showCard: true)
                                                    .frame(height: 84)
                                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                                Text(widget.name)
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(SSTheme.text)
                                                    .lineLimit(1)
                                            }
                                            .padding(8)
                                            .background(SSTheme.card.opacity(0.4),
                                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    Text("Install more packs from the Packs tab, or create your own.")
                        .font(.footnote)
                        .foregroundStyle(SSTheme.faint)
                }
                .padding(20)
            }
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func ref(pack: WidgetPack, widget: PackWidget) -> WidgetRef {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return WidgetRef(
            pack: pack.packKey,
            widget: widget.id,
            name: widget.name,
            config: trimmed.isEmpty ? nil : ["label": trimmed],
            layers: widget.layers
        )
    }
}
