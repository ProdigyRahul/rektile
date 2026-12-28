import Foundation

/// Only process totals and synthetic geometry appear in output. Absolute
/// CPU / I/O histories are deliberately converted to interval deltas.
struct Counters: Encodable {
    let residentBytes: UInt64
    let footprintBytes: UInt64
    let threads: UInt32
    let processes: UInt32
    let unavailable: UInt32
    let cpuUserNs: Int64
    let cpuKernelNs: Int64
    let wakeups: Int64
    let pageins: Int64
    let readBytes: Int64
    let writtenBytes: Int64
    let instructions: Int64
    let cycles: Int64
    let energyNj: Int64

    init(_ now: Usage, after start: Usage) {
        residentBytes = now.resident_bytes
        footprintBytes = now.footprint_bytes
        threads = now.threads
        processes = now.processes
        unavailable = now.unavailable
        func difference(_ path: KeyPath<Usage, UInt64>) -> Int64 {
            Int64(clamping: now[keyPath: path]) - Int64(clamping: start[keyPath: path])
        }
        cpuUserNs = difference(\.user_ns)
        cpuKernelNs = difference(\.kernel_ns)
        wakeups = difference(\.wakeups)
        pageins = difference(\.pageins)
        readBytes = difference(\.read_bytes)
        writtenBytes = difference(\.written_bytes)
        instructions = difference(\.instructions)
        cycles = difference(\.cycles)
        energyNj = difference(\.energy_nj)
    }
}

struct Readings {
    let process: Usage
    let family: Usage
    let time: UInt64
    init(_ pid: pid_t) {
        time = DispatchTime.now().uptimeNanoseconds
        process = measure_usage(pid, 0)
        family = measure_usage(pid, 1)
    }

    func since(_ before: Readings) -> Interval {
        Interval(
            durationNs: time - before.time, main: Counters(process, after: before.process),
            tree: Counters(family, after: before.family))
    }
}

struct Interval: Encodable {
    let durationNs: UInt64
    let main: Counters
    let tree: Counters
}

struct Scenario {
    let name: String
    let query: String
    let target: CGRect

    static func cases(in area: CGRect) -> [Scenario] {
        let width = area.width
        let height = area.height
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x: area.minX + x, y: area.maxY - y - h, width: w, height: h)
        }
        func center(_ w: CGFloat, _ h: CGFloat) -> CGRect {
            rect(floor((width - w) / 2), floor((height - h) / 2), w, h)
        }
        let half = (width / 2).rounded()
        let mid = (height / 2).rounded()
        let third = (width / 3).rounded()
        let six = (width * 0.6).rounded()
        let high = (height * 0.6).rounded()
        return [
            Scenario(
                name: "center-absolute", query: "position=center&absoluteWidth=500.0&absoluteHeight=400.0",
                target: center(500, 400)),
            Scenario(
                name: "left-half", query: "relativeWidth=0.5&relativeHeight=1.0",
                target: rect(0, 0, half, height)),
            Scenario(
                name: "right-half", query: "relativeWidth=0.5&relativeHeight=1.0&relativeXOffset=0.5",
                target: rect(width - half, 0, half, height)),
            Scenario(
                name: "top-half", query: "relativeWidth=1.0&relativeHeight=0.5",
                target: rect(0, 0, width, mid)),
            Scenario(
                name: "bottom-half", query: "relativeWidth=1.0&relativeHeight=0.5&relativeYOffset=0.5",
                target: rect(0, height - mid, width, mid)),
            Scenario(
                name: "quarter", query: "relativeWidth=0.5&relativeHeight=0.5",
                target: rect(0, 0, half, mid)),
            Scenario(
                name: "third", query: "relativeWidth=0.333333&relativeHeight=1.0",
                target: rect(0, 0, third, height)),
            Scenario(
                name: "sixth", query: "relativeWidth=0.333333&relativeHeight=0.5",
                target: rect(0, 0, third, mid)),
            Scenario(name: "maximize", query: "relativeWidth=1.0&relativeHeight=1.0", target: area),
            Scenario(
                name: "center-relative", query: "position=center&relativeWidth=0.6&relativeHeight=0.6",
                target: center(six, high)),
            Scenario(
                name: "absolute-position",
                query: "absoluteWidth=520&absoluteHeight=380&absoluteXOffset=100&absoluteYOffset=70",
                target: rect(100, 70, 520, 380)),
            Scenario(
                name: "center-mixed",
                query:
                    "position=center&absoluteWidth=500.0&relativeHeight=0.5&absoluteXOffset=0.0&absoluteYOffset=0.0",
                target: center(500, mid)),
        ]
    }
}

extension CGRect {
    func error(from expected: CGRect) -> CGFloat {
        max(
            abs(minX - expected.minX), abs(minY - expected.minY), abs(width - expected.width),
            abs(height - expected.height))
    }
    var samples: [Double] { [minX, minY, width, height] }
}

struct Trial: Encodable {
    let app: String
    let name: String
    let round: Int
    let status: String
    let firstChangeNs: UInt64?
    let matchedNs: UInt64?
    let lastChangeNs: UInt64?
    let frameEvents: Int
    let expected: [Double]
    let actual: [Double]
    let maxPointError: Double
    let usage: Interval
    let hostBusy: Double
}

struct Idle: Encodable {
    let app: String
    let phase: String
    let sample: Int
    let usage: Interval
    let hostBusy: Double
    let pressure: Int32
}

struct Report: Encodable {
    var schema = 1
    var started = ISO8601DateFormatter().string(from: Date())
    var versions: [String: String] = [:]
    var logicalCPUs = ProcessInfo.processInfo.activeProcessorCount
    var ramBytes = ProcessInfo.processInfo.physicalMemory
    var system = ProcessInfo.processInfo.operatingSystemVersionString
    var display: [Double] = []
    var scale: Double = 0
    var launchToReadyNs: UInt64?
    var hostIdleFraction: Double?
    var pressure: Int32?
    var thermal: Int?
    var trials: [Trial] = []
    var idle: [Idle] = []
    var notes: [String] = []
    var finished = false
}

func busyFraction(_ before: MachineLoad, _ after: MachineLoad) -> Double {
    guard after.ticks > before.ticks, after.idle >= before.idle else { return -1 }
    return 1 - Double(after.idle - before.idle) / Double(after.ticks - before.ticks)
}
