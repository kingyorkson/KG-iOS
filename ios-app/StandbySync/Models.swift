import Foundation

// MARK: - Groups

struct StandbyGroup: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var cols: Int
    var rows: Int
    var gap: Int
    var theme: GroupTheme?
    var sortOrder: Int?
}

struct GroupTheme: Codable, Hashable {
    var bg: String?
    var fg: String?
}

// MARK: - Widgets

struct WidgetRef: Codable, Hashable {
    var pack: String
    var widget: String
    var name: String?
    var config: [String: String]?
    /// Resolved at save time so the Roku never has to fetch a pack definition.
    var layers: [Layer]?

    var isMergeable: Bool {
        if widget == "battery" { return true }
        return layers?.isEmpty == false
    }
}

enum LayerType: String, Codable, CaseIterable, Identifiable {
    case rect, ellipse, line, text, image

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .rect: return "Rectangle"
        case .ellipse: return "Ellipse"
        case .line: return "Line"
        case .text: return "Text"
        case .image: return "Image"
        }
    }

    init(raw: String?) {
        switch raw?.lowercased() {
        case "ellipse": self = .ellipse
        case "line": self = .line
        case "text": self = .text
        case "image": self = .image
        default: self = .rect
        }
    }
}

struct Layer: Codable, Hashable, Identifiable {
    var id: String
    var type: LayerType
    var x: Double
    var y: Double
    var w: Double
    var h: Double
    var fill: String?
    var color: String?
    var text: String?
    var size: Double?
    var weight: String?
    var align: String?
    var valign: String?
    var src: String?
    var radius: Double?
    var opacity: Double?

    init(id: String = UUID().uuidString,
         type: LayerType,
         x: Double = 0, y: Double = 0, w: Double = 1, h: Double = 1,
         fill: String? = nil, color: String? = nil, text: String? = nil,
         size: Double? = nil, weight: String? = nil,
         align: String? = nil, valign: String? = nil,
         src: String? = nil, radius: Double? = nil, opacity: Double? = nil) {
        self.id = id
        self.type = type
        self.x = x; self.y = y; self.w = w; self.h = h
        self.fill = fill; self.color = color; self.text = text
        self.size = size; self.weight = weight
        self.align = align; self.valign = valign
        self.src = src; self.radius = radius; self.opacity = opacity
    }

    enum CodingKeys: String, CodingKey {
        case id, type, x, y, w, h, fill, color, text, size, weight, align, valign, src, radius, opacity
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? UUID().uuidString
        type = LayerType(raw: try? c.decode(String.self, forKey: .type))
        x = (try? c.decodeIfPresent(Double.self, forKey: .x)) ?? 0
        y = (try? c.decodeIfPresent(Double.self, forKey: .y)) ?? 0
        w = (try? c.decodeIfPresent(Double.self, forKey: .w)) ?? 1
        h = (try? c.decodeIfPresent(Double.self, forKey: .h)) ?? 1
        fill = try? c.decodeIfPresent(String.self, forKey: .fill)
        color = try? c.decodeIfPresent(String.self, forKey: .color)
        text = try? c.decodeIfPresent(String.self, forKey: .text)
        size = try? c.decodeIfPresent(Double.self, forKey: .size)
        weight = try? c.decodeIfPresent(String.self, forKey: .weight)
        align = try? c.decodeIfPresent(String.self, forKey: .align)
        valign = try? c.decodeIfPresent(String.self, forKey: .valign)
        src = try? c.decodeIfPresent(String.self, forKey: .src)
        radius = try? c.decodeIfPresent(Double.self, forKey: .radius)
        opacity = try? c.decodeIfPresent(Double.self, forKey: .opacity)
    }
}

// MARK: - Grid

struct GridCell: Codable, Identifiable, Hashable {
    var id: UUID
    var r: Int
    var c: Int
    var widget: WidgetRef?
    var spanW: Int
    var spanH: Int
    var anchorId: UUID?

    var isVisible: Bool { anchorId == nil }
}

// MARK: - Devices

struct PairedDevice: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var platform: String
    var model: String?
    var serial: String?
    var lanIp: String?
    var roomCode: String?
    var assignedGroupId: UUID?
    var stateVersion: Int?
    var lastSeenAt: String?
    var pairedAt: String?
    var standbyBehavior: String?
    var brightness: Int?

    var isOnline: Bool {
        guard let lastSeenAt, let date = DateParser.date(from: lastSeenAt) else { return false }
        return Date().timeIntervalSince(date) < 120
    }
}

/// A TV that has registered itself and is showing a pairing PIN. These rows come
/// from `pending_pairing_requests()` and refresh while the Add device sheet is open.
struct PairingRequest: Codable, Identifiable, Hashable {
    var deviceId: UUID
    var deviceName: String
    var model: String?
    var platform: String
    var roomCode: String?
    var lanIp: String?
    var firstSeen: String?
    var lastSeenAt: String?

    var id: UUID { deviceId }

    var secondsAgo: Int? {
        guard let lastSeenAt, let date = DateParser.date(from: lastSeenAt) else { return nil }
        return max(0, Int(Date().timeIntervalSince(date)))
    }

    var seenText: String {
        guard let secondsAgo else { return "just now" }
        if secondsAgo < 10 { return "just now" }
        if secondsAgo < 60 { return "\(secondsAgo)s ago" }
        return "\(secondsAgo / 60)m ago"
    }

    var displayModel: String {
        if let model, !model.isEmpty { return model }
        return "Roku"
    }
}

struct BatteryReport: Codable, Identifiable, Hashable {
    var id: UUID?
    var label: String
    var kind: String
    var controllerType: String?
    var level: Int
    var charging: Bool
    var reportedAt: String?
    var age: Int?
}

struct DeviceState: Codable {
    var paired: Bool
    var device: DeviceInfo?
    var group: StandbyGroup?
    var cells: [GridCell]?
    var battery: [BatteryReport]?
}

struct DeviceInfo: Codable, Hashable {
    var id: UUID
    var name: String
    var roomCode: String?
    var platform: String
    var standbyBehavior: String?
    var brightness: Int?
    var stateVersion: Int?
}

// MARK: - Packs

struct PackDefinition: Codable, Hashable {
    var format: String
    var packKey: String
    var name: String
    var author: String?
    var version: String?
    var description: String?
    var background: String?
    var widgets: [PackWidget]

    enum CodingKeys: String, CodingKey {
        case format
        case packKey = "id"
        case name, author, version, description, background, widgets
    }
}

struct PackWidget: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var layers: [Layer]
}

struct WidgetPack: Codable, Hashable, Identifiable {
    var packKey: String
    var name: String
    var version: String?
    var author: String?
    var description: String?
    var definition: PackDefinition
    var sourceUrl: String?

    var id: String { packKey }
    var widgets: [PackWidget] { definition.widgets }
}

enum DateParser {
    static let withFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func date(from string: String) -> Date? {
        withFractional.date(from: string) ?? plain.date(from: string)
    }
}
