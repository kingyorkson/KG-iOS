import SwiftUI

/// Renders one widget inside a slot. This is the only place that interprets the
/// pack layer format for the app; the Roku has its own renderer for the same data.
struct WidgetCanvas: View {
    let widget: WidgetRef
    var battery: [BatteryReport] = []
    var groupName: String = ""
    var showCard = true

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                if showCard {
                    RoundedRectangle(cornerRadius: min(size.width, size.height) * 0.06, style: .continuous)
                        .fill(SSTheme.card)
                }

                if widget.widget == "battery" {
                    BatteryBody(battery: battery)
                        .padding(size.width * 0.07)
                } else if let layers = widget.layers, !layers.isEmpty {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        ZStack(alignment: .topLeading) {
                            ForEach(layers) { layer in
                                layerView(layer, size: size, now: context.date)
                            }
                        }
                    }
                } else {
                    Text(widget.name ?? widget.widget.capitalized)
                        .font(.system(size: size.height * 0.12, weight: .medium, design: .rounded))
                        .foregroundStyle(SSTheme.dim)
                        .frame(width: size.width, height: size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: min(size.width, size.height) * 0.06, style: .continuous))
        }
    }

    @ViewBuilder
    private func layerView(_ layer: Layer, size: CGSize, now: Date) -> some View {
        let frame = CGRect(
            x: layer.x * size.width,
            y: layer.y * size.height,
            width: max(1, layer.w * size.width),
            height: max(1, layer.h * size.height)
        )

        switch layer.type {
        case .text:
            Text(Placeholders.resolve(layer.text ?? "", battery: battery, groupName: groupName,
                                      label: widget.config?["label"] ?? "", now: now))
                .font(.system(size: max(7, frame.height * (layer.size ?? 0.14) * 2.4),
                              weight: fontWeight(layer.weight),
                              design: .rounded))
                .foregroundStyle(Color(hex: layer.color ?? "#E8EEF8", fallback: SSTheme.text))
                .lineLimit(3)
                .minimumScaleFactor(0.4)
                .multilineTextAlignment(textAlignment(layer.align))
                .frame(width: frame.width, height: frame.height, alignment: alignment(layer))
                .position(x: frame.midX, y: frame.midY)
                .opacity(layer.opacity ?? 1)

        case .rect, .line:
            RoundedRectangle(cornerRadius: (layer.radius ?? 0) * min(frame.width, frame.height), style: .continuous)
                .fill(Color(hex: layer.fill ?? "#162033", fallback: SSTheme.line))
                .frame(width: frame.width, height: max(1, frame.height))
                .position(x: frame.midX, y: frame.midY)
                .opacity(layer.opacity ?? 1)

        case .ellipse:
            Ellipse()
                .fill(Color(hex: layer.fill ?? "#162033", fallback: SSTheme.line))
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
                .opacity(layer.opacity ?? 1)

        case .image:
            AsyncImage(url: URL(string: layer.src ?? "")) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.clear
            }
            .frame(width: frame.width, height: frame.height)
            .clipped()
            .position(x: frame.midX, y: frame.midY)
            .opacity(layer.opacity ?? 1)
        }
    }

    private func fontWeight(_ weight: String?) -> Font.Weight {
        switch weight?.lowercased() {
        case "bold": return .bold
        case "semibold": return .semibold
        case "light": return .light
        case "medium": return .medium
        default: return .regular
        }
    }

    private func textAlignment(_ align: String?) -> TextAlignment {
        switch align?.lowercased() {
        case "center": return .center
        case "right": return .trailing
        default: return .leading
        }
    }

    private func alignment(_ layer: Layer) -> Alignment {
        switch layer.align?.lowercased() {
        case "center":
            return layer.valign == "top" ? .top : (layer.valign == "bottom" ? .bottom : .center)
        case "right":
            return .trailing
        default:
            return .leading
        }
    }
}

private struct BatteryBody: View {
    let battery: [BatteryReport]

    var body: some View {
        GeometryReader { geo in
            let rows = battery.sorted { $0.kind < $1.kind }
            if rows.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Battery")
                        .font(.system(size: geo.size.height * 0.11, weight: .medium, design: .rounded))
                        .foregroundStyle(SSTheme.dim)
                    Spacer()
                    Text("No devices on Wi-Fi")
                        .font(.system(size: geo.size.height * 0.11, design: .rounded))
                        .foregroundStyle(SSTheme.faint)
                    Spacer()
                }
            } else {
                VStack(alignment: .leading, spacing: geo.size.height * 0.04) {
                    Text("Battery")
                        .font(.system(size: geo.size.height * 0.09, weight: .medium, design: .rounded))
                        .foregroundStyle(SSTheme.dim)
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: geo.size.height * 0.012) {
                            HStack {
                                Text(item.label)
                                    .font(.system(size: geo.size.height * 0.075, design: .rounded))
                                    .foregroundStyle(SSTheme.text)
                                Spacer()
                                Text("\(item.level)%")
                                    .font(.system(size: geo.size.height * 0.075, weight: .semibold, design: .rounded))
                                    .foregroundStyle(SSTheme.text)
                            }
                            GeometryReader { bar in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(SSTheme.line)
                                    Capsule()
                                        .fill(item.level > 50 ? SSTheme.ok : (item.level > 20 ? SSTheme.accent : SSTheme.warn))
                                        .frame(width: bar.size.width * CGFloat(max(0, min(100, item.level))) / 100)
                                }
                            }
                            .frame(height: max(2, geo.size.height * 0.016))
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
