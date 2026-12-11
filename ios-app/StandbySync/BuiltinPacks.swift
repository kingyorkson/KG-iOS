import Foundation

/// Widgets that ship with the app. They are ordinary packs: the editor, the
/// Roku renderer and exported packs all speak the same format.
enum BuiltinPacks {
    static let all: [WidgetPack] = [clock, battery, signature]

    static let clock: WidgetPack = pack(
        key: "com.kingglance.clock",
        name: "Clock",
        description: "Large time with the date underneath.",
        widgets: [
            PackWidget(id: "clock", name: "Clock", layers: [
                Layer(type: .rect, x: 0, y: 0, w: 1, h: 1, fill: "#162033", radius: 0.06),
                Layer(type: .text, x: 0.06, y: 0.14, w: 0.88, h: 0.46,
                      color: "#E8EEF8", text: "{{time.hm}}", size: 0.42, weight: "bold",
                      align: "center", valign: "center"),
                Layer(type: .text, x: 0.06, y: 0.62, w: 0.88, h: 0.14,
                      color: "#8FA3BF", text: "{{date.weekday}}", size: 0.11, weight: "regular",
                      align: "center", valign: "center"),
                Layer(type: .text, x: 0.06, y: 0.78, w: 0.88, h: 0.12,
                      color: "#5C6F8A", text: "{{date.month}} {{date.day}}", size: 0.09,
                      align: "center", valign: "center")
            ])
        ]
    )

    static let battery: WidgetPack = pack(
        key: "com.kingglance.battery",
        name: "Battery",
        description: "Phone and controller levels, hidden when they leave the house.",
        widgets: [
            PackWidget(id: "battery", name: "Battery", layers: [
                Layer(type: .text, x: 0.07, y: 0.08, w: 0.86, h: 0.16,
                      color: "#8FA3BF", text: "Battery", size: 0.09, align: "left"),
                Layer(type: .text, x: 0.07, y: 0.32, w: 0.86, h: 0.5,
                      color: "#E8EEF8", text: "{{battery.list}}", size: 0.12, align: "left")
            ])
        ]
    )

    static let signature: WidgetPack = pack(
        key: "com.kingglance.signature",
        name: "Signature",
        description: "A quiet card with a label you can type.",
        widgets: [
            PackWidget(id: "signature", name: "Signature", layers: [
                Layer(type: .rect, x: 0, y: 0, w: 1, h: 1, fill: "#162033", radius: 0.08),
                Layer(type: .text, x: 0.08, y: 0.3, w: 0.84, h: 0.4,
                      color: "#F2C14E", text: "{{label}}", size: 0.2, weight: "bold",
                      align: "center", valign: "center")
            ])
        ]
    )

    static func pack(key: String, name: String, description: String, widgets: [PackWidget]) -> WidgetPack {
        WidgetPack(
            packKey: key,
            name: name,
            version: "1.0.0",
            author: "King Glance",
            description: description,
            definition: PackDefinition(
                format: "standbypack/1",
                packKey: key,
                name: name,
                author: "King Glance",
                version: "1.0.0",
                description: description,
                background: nil,
                widgets: widgets
            ),
            sourceUrl: nil
        )
    }
}
