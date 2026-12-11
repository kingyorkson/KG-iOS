import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let standbyPack = UTType(exportedAs: "com.kingglance.standbypack", conformingTo: .json)
}

struct PacksView: View {
    @EnvironmentObject private var store: AppStore

    @State private var showCreator = false
    @State private var importing = false
    @State private var previewPack: WidgetPack?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Text("Packs are plain JSON. Every widget in them is drawn by the same layer renderer on the phone and on the Roku.")
                        .font(.footnote)
                        .foregroundStyle(SSTheme.dim)

                    ForEach(store.library, id: \.packKey) { pack in
                        card(pack)
                    }
                }
                .padding(20)
            }
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("Packs")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        importing = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .accessibilityLabel("Import a pack")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreator = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Create a pack")
                }
            }
            .sheet(isPresented: $showCreator) {
                PackCreatorView()
            }
            .sheet(item: $previewPack) { pack in
                PackPreviewView(pack: pack)
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: [.standbyPack, .json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    Task { await store.handleIncomingFile(url) }
                case .failure(let error):
                    store.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func card(_ pack: WidgetPack) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(pack.name)
                        .font(.headline)
                        .foregroundStyle(SSTheme.text)
                    Text(pack.author ?? "Unknown author")
                        .font(.caption)
                        .foregroundStyle(SSTheme.faint)
                }
                Spacer()
                Text("\(pack.widgets.count) widget\(pack.widgets.count == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(SSTheme.dim)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(SSTheme.bg.opacity(0.6), in: Capsule())
            }

            if let description = pack.description, !description.isEmpty {
                Text(description)
                    .font(.caption)
                    .foregroundStyle(SSTheme.dim)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(pack.widgets, id: \.id) { widget in
                        Button {
                            previewPack = pack
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                WidgetCanvas(
                                    widget: WidgetRef(
                                        pack: pack.packKey,
                                        widget: widget.id,
                                        name: widget.name,
                                        config: nil,
                                        layers: widget.layers
                                    )
                                )
                                .frame(width: 148, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                Text(widget.name)
                                    .font(.caption2)
                                    .foregroundStyle(SSTheme.dim)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(SSTheme.card.opacity(0.4), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(SSTheme.line.opacity(0.6), lineWidth: 1)
        )
    }
}

struct PackPreviewView: View {
    let pack: WidgetPack

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(pack.description ?? "")
                        .font(.subheadline)
                        .foregroundStyle(SSTheme.dim)

                    ForEach(pack.widgets, id: \.id) { widget in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(widget.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SSTheme.dim)
                            WidgetCanvas(
                                widget: WidgetRef(
                                    pack: pack.packKey,
                                    widget: widget.id,
                                    name: widget.name,
                                    config: nil,
                                    layers: widget.layers
                                )
                            )
                            .frame(height: 170)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                }
                .padding(20)
            }
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle(pack.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
