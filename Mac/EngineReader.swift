import Foundation
import RektileBlood

/// Reads JSON written by the Blood engine directly from its output buffer.
/// Foundation's general decoder keeps several times more memory than these
/// settings occupy. This handles only the types the engine emits: objects,
/// arrays, strings, integers, booleans and null. Files written by a person
/// or sent to the control socket still go through Foundation.
struct EngineReader {
    struct Malformed: LocalizedError {
        let offset: Int
        var errorDescription: String? { "The layout engine returned unreadable data near byte \(offset)." }
    }

    private let bytes: UnsafeBufferPointer<UInt8>
    private var at = 0
    private var depth = 0

    /// Run one engine call against its own mapping. The engine writes a
    /// prefix and returns its length, or a negative message length. Pages it
    /// never reaches stay untouched, and the rest go straight back to the
    /// system instead of lingering in the allocator. The reader never
    /// outlives the mapping.
    static func call<T>(
        capacity: Int, failure: @autoclosure () -> Error,
        _ request: (UnsafeMutablePointer<UInt8>, Int) -> Int64, read: (inout EngineReader) throws -> T
    ) throws -> T {
        guard let mapping = mmap(nil, capacity, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0),
            mapping != MAP_FAILED
        else { throw POSIXError(.ENOMEM) }
        defer { munmap(mapping, capacity) }
        let base = mapping.bindMemory(to: UInt8.self, capacity: capacity)
        // Loading settings takes more engine scratch space than a layout
        // step. Leaving returns it. The next call allocates what it needs.
        _ = blood_thread_enter()
        let count = request(base, capacity)
        let trap = blood_last_trap_code()
        blood_thread_leave()
        guard trap == 0 else { throw EngineError.trap(trap) }
        guard count != 0, count <= capacity, count >= -capacity else { throw failure() }
        let used = UnsafeBufferPointer(start: base, count: Int(count.magnitude))
        if count < 0 { throw SettingsError(String(decoding: used, as: UTF8.self)) }
        var reader = EngineReader(used)
        let value = try read(&reader)
        try reader.finish()
        return value
    }

    init(_ bytes: UnsafeBufferPointer<UInt8>) { self.bytes = bytes }

    func malformed() -> Malformed { Malformed(offset: at) }

    private mutating func peek() throws -> UInt8 {
        while at < bytes.count {
            switch bytes[at] {
            case 0x20, 0x09, 0x0A, 0x0D: at += 1
            default: return bytes[at]
            }
        }
        throw malformed()
    }

    private mutating func expect(_ byte: UInt8) throws {
        guard try peek() == byte else { throw malformed() }
        at += 1
    }

    private mutating func take(_ byte: UInt8) throws -> Bool {
        guard try peek() == byte else { return false }
        at += 1
        return true
    }

    private mutating func literal(_ text: StaticString) -> Bool {
        let count = text.utf8CodeUnitCount
        guard bytes.count - at >= count, memcmp(bytes.baseAddress! + at, text.utf8Start, count) == 0 else {
            return false
        }
        at += count
        return true
    }

    private mutating func enter() throws {
        guard depth < 32 else { throw malformed() }
        depth += 1
    }

    /// Trailing bytes mean that the two sides disagree about the format.
    mutating func finish() throws {
        while at < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[at]) { at += 1 }
        guard at == bytes.count else { throw malformed() }
    }

    /// Call `field` once per member. It returns false for a name it does
    /// not recognize, and the value is skipped. The engine encodes a struct,
    /// so exactly `count` known members means that none was left out.
    mutating func object(
        _ count: Int, _ field: (String, inout EngineReader) throws -> Bool
    ) throws {
        try enter()
        try expect(UInt8(ascii: "{"))
        var known = 0
        if try !take(UInt8(ascii: "}")) {
            repeat {
                let name = try string()
                try expect(UInt8(ascii: ":"))
                if try field(name, &self) { known += 1 } else { try skip() }
            } while try take(UInt8(ascii: ","))
            try expect(UInt8(ascii: "}"))
        }
        guard known == count else { throw malformed() }
        depth -= 1
    }

    mutating func dictionary() throws -> [String: String] {
        try enter()
        try expect(UInt8(ascii: "{"))
        var result: [String: String] = [:]
        if try !take(UInt8(ascii: "}")) {
            repeat {
                let name = try string()
                try expect(UInt8(ascii: ":"))
                guard result.updateValue(try string(), forKey: name) == nil else { throw malformed() }
            } while try take(UInt8(ascii: ","))
            try expect(UInt8(ascii: "}"))
        }
        depth -= 1
        return result
    }

    /// `expected` only sizes the storage up front. Growing in steps would
    /// leave a page behind in the allocator for every size on the way.
    mutating func array<T>(
        expected: Int = 0, _ element: (inout EngineReader) throws -> T
    ) throws -> [T] {
        try enter()
        try expect(UInt8(ascii: "["))
        var result: [T] = []
        if expected > 0 { result.reserveCapacity(expected) }
        if try !take(UInt8(ascii: "]")) {
            repeat { result.append(try element(&self)) } while try take(UInt8(ascii: ","))
            try expect(UInt8(ascii: "]"))
        }
        depth -= 1
        return result
    }

    mutating func strings() throws -> [String] { try array { try $0.string() } }

    mutating func bool() throws -> Bool {
        _ = try peek()
        if literal("true") { return true }
        if literal("false") { return false }
        throw malformed()
    }

    mutating func integer<T: FixedWidthInteger>(_ type: T.Type = T.self) throws -> T {
        let negative = try peek() == UInt8(ascii: "-")
        if negative { at += 1 }
        let start = at
        var value: T = 0
        while at < bytes.count, case let digit = bytes[at] &- UInt8(ascii: "0"), digit < 10 {
            let (scaled, high) = value.multipliedReportingOverflow(by: 10)
            let (next, low) =
                negative
                ? scaled.subtractingReportingOverflow(T(digit)) : scaled.addingReportingOverflow(T(digit))
            guard !high, !low else { throw malformed() }
            value = next
            at += 1
        }
        // Neither a leading zero nor a fraction or exponent is an integer.
        guard at > start, at == start + 1 || bytes[start] != UInt8(ascii: "0"),
            at == bytes.count || ![UInt8(ascii: "."), UInt8(ascii: "e"), UInt8(ascii: "E")].contains(bytes[at])
        else { throw malformed() }
        return value
    }

    mutating func optional<T>(_ value: (inout EngineReader) throws -> T) throws -> T? {
        _ = try peek()
        return literal("null") ? nil : try value(&self)
    }

    mutating func string() throws -> String {
        try expect(UInt8(ascii: "\""))
        let start = at
        while at < bytes.count {
            switch bytes[at] {
            case UInt8(ascii: "\""):
                defer { at += 1 }
                return String(decoding: bytes[start..<at], as: UTF8.self)
            case UInt8(ascii: "\\"): return try escaped(from: start)
            case 0..<0x20: throw malformed()
            default: at += 1
            }
        }
        throw malformed()
    }

    private mutating func escaped(from start: Int) throws -> String {
        var text = Array(bytes[start..<at])
        while at < bytes.count {
            let byte = bytes[at]
            at += 1
            switch byte {
            case UInt8(ascii: "\""): return String(decoding: text, as: UTF8.self)
            case 0..<0x20: throw malformed()
            case UInt8(ascii: "\\"):
                guard at < bytes.count else { throw malformed() }
                let code = bytes[at]
                at += 1
                switch code {
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): text.append(code)
                case UInt8(ascii: "b"): text.append(0x08)
                case UInt8(ascii: "f"): text.append(0x0C)
                case UInt8(ascii: "n"): text.append(0x0A)
                case UInt8(ascii: "r"): text.append(0x0D)
                case UInt8(ascii: "t"): text.append(0x09)
                case UInt8(ascii: "u"): text.append(contentsOf: try scalar().utf8)
                default: throw malformed()
                }
            default: text.append(byte)
            }
        }
        throw malformed()
    }

    private mutating func scalar() throws -> Character {
        let first = try unit()
        if let scalar = Unicode.Scalar(first) { return Character(scalar) }
        guard UTF16.isLeadSurrogate(first), literal("\\u") else { throw malformed() }
        let second = try unit()
        guard UTF16.isTrailSurrogate(second) else { throw malformed() }
        return Character(UTF16.decode(UTF16.EncodedScalar([first, second])))
    }

    private mutating func unit() throws -> UInt16 {
        guard bytes.count - at >= 4 else { throw malformed() }
        var value: UInt16 = 0
        for byte in bytes[at..<at + 4] {
            guard let digit = Character(Unicode.Scalar(byte)).hexDigitValue else { throw malformed() }
            value = value << 4 | UInt16(digit)
        }
        at += 4
        return value
    }

    mutating func skip() throws {
        switch try peek() {
        case UInt8(ascii: "\""): _ = try string()
        case UInt8(ascii: "{"): try object(0) { _, _ in false }
        case UInt8(ascii: "["): _ = try array { try $0.skip() }
        case UInt8(ascii: "t"), UInt8(ascii: "f"): _ = try bool()
        case UInt8(ascii: "n"): guard literal("null") else { throw malformed() }
        default: _ = try integer(Int64.self)
        }
    }
}
