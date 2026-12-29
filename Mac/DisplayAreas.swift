import CoreGraphics
import RektileBlood

/// The shares of a wide display that each act as a display of their own.
struct DisplaySplit: Codable, Equatable, Sendable {
    var name: String
    var split: [Int64]
}

extension DisplaySplit {
    init(reading input: inout EngineReader) throws {
        self.init(name: "", split: [])
        try input.object(2) { name, value in
            switch name {
            case "name": self.name = try value.string()
            case "split": split = try value.array { try $0.integer() }
            default: return false
            }
            return true
        }
    }
}

extension Display {
    /// The first area keeps the number of its display. The others add their
    /// position above the 32 bits that macOS uses.
    var screenNumber: CGDirectDisplayID { CGDirectDisplayID(truncatingIfNeeded: id) }

    func areas(_ parts: [Int64]) -> [Display] {
        var (outer, inner) = (Frame(bounds), Frame(usable))
        var frames = [Frame](repeating: Frame(), count: parts.count * 2)
        let count = rt_split_display(&outer, &inner, parts, parts.count, &frames, frames.count)
        guard count == parts.count, blood_last_trap_code() == 0 else { return [self] }
        let sides = count == 2 ? ["left", "right"] : count == 3 ? ["left", "center", "right"] : []
        return parts.indices.map { index in
            var area = Display(
                id: id + UInt64(index) << 32,
                name: "\(name) (\(sides.indices.contains(index) ? sides[index] : String(index + 1)))",
                bounds: frames[index * 2].rect, usable: frames[index * 2 + 1].rect)
            area.builtIn = builtIn
            area.dockAtRight = dockAtRight && index == parts.count - 1
            area.uuid = index == 0 ? uuid : "\(identity)#\(index)"
            return area
        }
    }
}

extension Array where Element == Display {
    func split(by settings: [DisplaySplit]) -> [Display] {
        settings.isEmpty
            ? self
            : flatMap { display in
                settings.first { $0.name == display.name }.map { display.areas($0.split) } ?? [display]
            }
    }
}
