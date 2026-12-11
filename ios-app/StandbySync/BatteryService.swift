import Foundation
import GameController
import UIKit

/// Reads the phone battery plus any connected controller batteries, and pushes
/// them to Supabase only while the paired Roku answers on the local network.
@MainActor
final class BatteryService {
    static let shared = BatteryService()

    struct Sample {
        var label: String
        var kind: String          // phone | tablet | controller
        var controllerType: String?
        var level: Int
        var charging: Bool
    }

    private var started = false

    func start() {
        guard !started else { return }
        started = true
        UIDevice.current.isBatteryMonitoringEnabled = true
    }

    func snapshot() -> [Sample] {
        var samples: [Sample] = []

        let device = UIDevice.current
        let raw = device.batteryLevel
        if raw >= 0 {
            let state = device.batteryState
            let isPad = device.model.hasPrefix("iPad")
            samples.append(Sample(
                label: isPad ? "iPad" : "iPhone",
                kind: isPad ? "tablet" : "phone",
                controllerType: nil,
                level: Int((raw * 100).rounded()),
                charging: state == .charging || state == .full
            ))
        }

        for controller in GCController.controllers() {
            guard let battery = controller.battery else { continue }
            let level = Int((battery.batteryLevel * 100).rounded())
            guard level >= 0 else { continue }
            let kind = controllerKind(controller)
            samples.append(Sample(
                label: kind.label,
                kind: "controller",
                controllerType: kind.id,
                level: level,
                charging: battery.batteryState == .charging
            ))
        }

        return samples
    }

    private func controllerKind(_ controller: GCController) -> (id: String, label: String) {
        switch controller.productCategory.lowercased() {
        case let value where value.contains("xbox"):
            return ("xbox", "Xbox")
        case let value where value.contains("dualsense"),
             let value where value.contains("dualshock"),
             let value where value.contains("playstation"):
            return ("playstation", "PlayStation")
        case let value where value.contains("joy-con"),
             let value where value.contains("joycon"):
            return ("joycon", "Joy-Con")
        case let value where value.contains("switch"):
            return ("switch", "Switch")
        default:
            return ("mfi", "Controller")
        }
    }
}
