import SwiftUI

struct PackCreatorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var author = ""
    @State private var descriptionText = ""
    @State private var widgetName = ""
    @State private var background = "#0B1220"
    @State private var layers: [Layer] = [
        Layer(type: .text, x: 0.06, y: 0.22, w: 0.88, h: 0.38,
              color: "#E8EEF8", text: "{{time.hm}}", size: 0.34,
              weight: "bold", align: "center", valign: "center")
    ]

    @State private var exportURL: URL?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WidgetCanvas(widget: previewWidget)
                        .frame(height: 180)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section("Pack") {
                    TextField("Pack name", text: $name)
                    TextField("Author", text: $author)
                    TextField("Description", text: $descriptionText, axis: .vertical)
                        .lineLimit(2...4)
                    HStack {
                        Text("Background")
                        Spacer()
                        TextField("#0B1220", text: $background)
                            .multilineTextAlignment(.trailing)
                            .font(.body.monospaced())
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: background, fallback: SSTheme.bg))
                            .frame(width: 28, height: 28)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(SSTheme.line, lineWidth: 1)
                            )
                    }
                }

                Section {
                    TextField("Widget name", text: $widgetName)
                } header: {
                    Text("Widget")
                } footer: {
                    Text("A pack can hold several widgets. This creator exports one; duplicate the file to add more.")
                        .font(.caption)
                }

                Section {
                    ForEach($layers) { $layer in
                        LayerEditor(layer: $layer) {
                            layers.removeAll { $0.id == $layer.wrappedValue.id }
                        }
                    }

                    Menu {
                        Button {
                            addText()
                        } label: {
                            Label("Text", systemImage: "textformat")
                        }
                        Button {
                            addShape(.rect)
                        } label: {
                            Label("Rectangle", systemImage: "rectangle")
                        }
                        Button {
                            addShape(.ellipse)
                        } label: {
                            Label("Ellipse", systemImage: "circle")
                        }
                        Button {
                            addImage()
                        } label: {
                            Label("Image from URL", systemImage: "photo")
                        }
                    } label: {
                        Label("Add layer", systemImage: "plus.circle")
                            .foregroundStyle(SSTheme.accent)
                    }
                } header: {
                    Text("Layers")
                } footer: {
                    Text("Coordinates are 0–1 relative to the slot. Placeholders: {{time}}, {{time.hm}}, {{date}}, {{battery.list}}, {{group.name}}, {{label}}.")
                        .font(.caption)
                }

                Section {
                    Button {
                        Task { await save() }
                    } label: {
                        HStack {
                            Text("Save to my packs")
                            Spacer()
                            if saving { ProgressView().tint(SSTheme.accent) }
                        }
                        .foregroundStyle(SSTheme.accent)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || saving)

                    Button {
                        exportURL = makeExport()
                    } label: {
                        Label("Export .standbypack", systemImage: "square.and.arrow.up")
                            .foregroundStyle(SSTheme.text)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SSTheme.bg.ignoresSafeArea())
            .navigationTitle("New pack")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: Binding(
                get: { exportURL != nil },
                set: { if !$0 { exportURL = nil } }
            )) {
                if let url = exportURL {
                    exportSheet(url)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func exportSheet(_ url: URL) -> some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "doc.badge.arrow.up")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(SSTheme.accent)
                Text(url.lastPathComponent)
                    .font(.subheadline.monospaced())
                    .foregroundStyle(SSTheme.dim)
                ShareLink(item: url) {
                    Label("Share pack", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(SSTheme.accent, in: Capsule())
                        .foregroundStyle(.black)
                }
                Text("Share the file, or copy it to Files. Tapping a .standbypack in Safari opens StandbySync.")
                    .font(.caption)
                    .foregroundStyle(SSTheme.faint)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SSTheme.bg.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { exportURL = nil }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Model

    private var previewWidget: WidgetRef {
        WidgetRef(
            pack: "preview",
            widget: "preview",
            name: widgetName.isEmpty ? (name.isEmpty ? "Preview" : name) : widgetName,
            config: nil,
            layers: layers
        )
    }

    private var definition: PackDefinition {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAuthor = author.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDescription = descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedWidget = widgetName.trimmingCharacters(in: .whitespacesAndNewlines)
        let packName = trimmedName.isEmpty ? "Untitled pack" : trimmedName
        let widget = trimmedWidget.isEmpty ? packName : trimmedWidget

        return PackDefinition(
            format: "standbypack/1",
            packKey: "user.\(slug(packName))",
            name: packName,
            author: trimmedAuthor.isEmpty ? nil : trimmedAuthor,
            version: "1.0.0",
            description: trimmedDescription.isEmpty ? nil : trimmedDescription,
            background: background,
            widgets: [
                PackWidget(
                    id: slug(widget),
                    name: widget,
                    layers: layers
                )
            ]
        )
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            try await store.savePack(definition)
            store.toast = "Saved \(definition.name)"
            dismiss()
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }

    private func makeExport() -> URL? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(definition) else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(definition.packKey).standbypack")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    private func slug(_ input: String) -> String {
        var out = ""
        for scalar in input.lowercased().unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                out.unicodeScalars.append(scalar)
            } else if !out.hasSuffix("-") {
                out.append("-")
            }
        }
        let trimmed = out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "widget" : trimmed
    }

    // MARK: - Layers

    private func addText() {
        layers.append(
            Layer(type: .text, x: 0.08, y: 0.15, w: 0.84, h: 0.3,
                  color: "#E8EEF8", text: "{{label}}", size: 0.22,
                  weight: "semibold", align: "center", valign: "center")
        )
    }

    private func addShape(_ type: LayerType) {
        layers.append(
            Layer(type: type, x: 0.08, y: 0.08, w: 0.84, h: 0.84,
                  fill: "#162033", radius: type == .rect ? 0.08 : nil)
        )
    }

    private func addImage() {
        layers.append(
            Layer(type: .image, x: 0.05, y: 0.05, w: 0.9, h: 0.9,
                  src: "https://picsum.photos/600/600")
        )
    }
}

private struct LayerEditor: View {
    @Binding var layer: Layer
    var onDelete: () -> Void

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Type", selection: $layer.type) {
                    ForEach(LayerType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }

                if layer.type == .text {
                    TextField("Text", text: stringBinding(\.text), axis: .vertical)
                        .lineLimit(1...3)
                        .font(.body.monospaced())

                    HStack {
                        Text("Color")
                        Spacer()
                        hexField(\.color)
                    }

                    slider("Size", doubleBinding(\.size, fallback: 0.18), range: 0.03...0.7)

                    Picker("Weight", selection: stringBinding(\.weight, fallback: "regular")) {
                        Text("Regular").tag("regular")
                        Text("Medium").tag("medium")
                        Text("Semibold").tag("semibold")
                        Text("Bold").tag("bold")
                    }

                    Picker("Align", selection: stringBinding(\.align, fallback: "left")) {
                        Text("Left").tag("left")
                        Text("Center").tag("center")
                        Text("Right").tag("right")
                    }

                    Picker("Vertical", selection: stringBinding(\.valign, fallback: "center")) {
                        Text("Top").tag("top")
                        Text("Center").tag("center")
                        Text("Bottom").tag("bottom")
                    }
                } else if layer.type == .image {
                    TextField("Image URL", text: stringBinding(\.src))
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    HStack {
                        Text("Fill")
                        Spacer()
                        hexField(\.fill)
                    }
                    slider("Corner radius", doubleBinding(\.radius, fallback: 0), range: 0...0.5)
                }

                slider("X", doubleBinding(\.x, fallback: 0), range: 0...1)
                slider("Y", doubleBinding(\.y, fallback: 0), range: 0...1)
                slider("Width", doubleBinding(\.w, fallback: 1), range: 0.02...1)
                slider("Height", doubleBinding(\.h, fallback: 1), range: 0.02...1)
                slider("Opacity", doubleBinding(\.opacity, fallback: 1), range: 0.05...1)

                Button(role: .destructive, action: onDelete) {
                    Label("Delete layer", systemImage: "trash")
                }
            }
            .padding(.vertical, 6)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(SSTheme.accent)
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(SSTheme.text)
                    .lineLimit(1)
            }
        }
    }

    private var title: String {
        if layer.type == .text {
            let text = layer.text ?? ""
            return "Text · \(text.isEmpty ? "empty" : text)"
        }
        return layer.type.displayName
    }

    private var icon: String {
        switch layer.type {
        case .text: return "textformat"
        case .ellipse: return "circle"
        case .line: return "line.diagonal"
        case .image: return "photo"
        default: return "rectangle"
        }
    }

    private func slider(_ label: String, _ value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.subheadline)
                .frame(width: 88, alignment: .leading)
            Slider(value: value, in: range)
                .tint(SSTheme.accent)
            Text(String(format: "%.2f", value.wrappedValue))
                .font(.caption.monospacedDigit())
                .foregroundStyle(SSTheme.faint)
                .frame(width: 38, alignment: .trailing)
        }
    }

    private func hexField(_ keyPath: WritableKeyPath<Layer, String?>) -> some View {
        TextField("#RRGGBB", text: Binding(
            get: { layer[keyPath: keyPath] ?? "" },
            set: { layer[keyPath: keyPath] = $0.isEmpty ? nil : $0 }
        ))
        .multilineTextAlignment(.trailing)
        .font(.body.monospaced())
        .frame(maxWidth: 120)
    }

    private func stringBinding(_ keyPath: WritableKeyPath<Layer, String?>,
                               fallback: String = "") -> Binding<String> {
        Binding(
            get: { layer[keyPath: keyPath] ?? fallback },
            set: { layer[keyPath: keyPath] = $0 }
        )
    }

    private func doubleBinding(_ keyPath: WritableKeyPath<Layer, Double?>,
                               fallback: Double) -> Binding<Double> {
        Binding(
            get: { layer[keyPath: keyPath] ?? fallback },
            set: { layer[keyPath: keyPath] = $0 }
        )
    }

    private func doubleBinding(_ keyPath: WritableKeyPath<Layer, Double>,
                               fallback: Double) -> Binding<Double> {
        Binding(
            get: { layer[keyPath: keyPath] },
            set: { layer[keyPath: keyPath] = $0 }
        )
    }
}
