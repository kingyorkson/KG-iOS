import SwiftUI

extension Color {
    init(hex: String, fallback: Color = .white) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let int = UInt32(value, radix: 16) else {
            self = fallback
            return
        }
        self = Color(
            .sRGB,
            red: Double((int >> 16) & 0xFF) / 255,
            green: Double((int >> 8) & 0xFF) / 255,
            blue: Double(int & 0xFF) / 255,
            opacity: 1
        )
    }
}

enum SSTheme {
    static let bg = Color(hex: "#0B1220", fallback: .black)
    static let card = Color(hex: "#162033", fallback: .gray)
    static let line = Color(hex: "#22304A", fallback: .gray)
    static let text = Color(hex: "#E8EEF8", fallback: .white)
    static let dim = Color(hex: "#8FA3BF", fallback: .gray)
    static let faint = Color(hex: "#5C6F8A", fallback: .gray)
    static let accent = Color(hex: "#F2C14E", fallback: .yellow)
    static let ok = Color(hex: "#3DDC97", fallback: .green)
    static let warn = Color(hex: "#F26D6D", fallback: .red)

    static let cardRadius: CGFloat = 18
}

extension StandbyGroup {
    var backgroundColor: Color { Color(hex: theme?.bg ?? "#0B1220", fallback: SSTheme.bg) }
    var foregroundColor: Color { Color(hex: theme?.fg ?? "#E8EEF8", fallback: SSTheme.text) }
}

/// Resolves {{placeholders}} in pack text. Mirrors the Roku implementation.
enum Placeholders {
    static func resolve(_ template: String, battery: [BatteryReport], groupName: String,
                        label: String = "", now: Date = Date()) -> String {
        guard template.contains("{{") else { return template }
        var out = template

        let cal = Calendar.current
        let h24 = cal.component(.hour, from: now)
        let minute = cal.component(.minute, from: now)
        let second = cal.component(.second, from: now)
        let h12 = h24 % 12 == 0 ? 12 : h24 % 12

        func two(_ n: Int) -> String { String(format: "%02d", n) }

        out = out.replacingOccurrences(of: "{{time.hms}}", with: "\(two(h24)):\(two(minute)):\(two(second))")
        out = out.replacingOccurrences(of: "{{time.hm}}", with: "\(two(h24)):\(two(minute))")
        out = out.replacingOccurrences(of: "{{time.h12}}", with: "\(h12):\(two(minute))")
        out = out.replacingOccurrences(of: "{{time.ampm}}", with: h24 < 12 ? "AM" : "PM")
        out = out.replacingOccurrences(of: "{{time}}", with: "\(two(h24)):\(two(minute))")

        let weekday = now.formatted(.dateTime.weekday(.wide))
        let month = now.formatted(.dateTime.month(.wide))
        let shortMonth = now.formatted(.dateTime.month(.abbreviated))
        let day = cal.component(.day, from: now)

        out = out.replacingOccurrences(of: "{{date.weekday}}", with: weekday)
        out = out.replacingOccurrences(of: "{{date.month}}", with: month)
        out = out.replacingOccurrences(of: "{{date.day}}", with: "\(day)")
        out = out.replacingOccurrences(of: "{{date.short}}", with: "\(shortMonth) \(day)")
        out = out.replacingOccurrences(of: "{{date}}", with: "\(weekday), \(month) \(day)")

        out = out.replacingOccurrences(of: "{{battery.list}}",
                                       with: battery.map { "\($0.label) \($0.level)%" }.joined(separator: "   "))
        out = out.replacingOccurrences(of: "{{battery.phone}}",
                                       with: battery.first(where: { $0.kind == "phone" }).map { "\($0.level)%" } ?? "")
        out = out.replacingOccurrences(of: "{{group.name}}", with: groupName)
        out = out.replacingOccurrences(of: "{{label}}", with: label)
        return out
    }
}
