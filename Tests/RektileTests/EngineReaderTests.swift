import Foundation
import RektileBlood
import Testing

@testable import Rektile

struct EngineReaderTests {
    private func read<T>(_ text: String, _ body: (inout EngineReader) throws -> T) throws -> T {
        try Array(text.utf8).withUnsafeBufferPointer { bytes in
            var reader = EngineReader(bytes)
            let value = try body(&reader)
            try reader.finish()
            return value
        }
    }

    @Test func stringsMatchFoundation() throws {
        for text in [
            #""""#, #""plain""#, #""é 漢 😀""#, #""\"\\\/\b\f\n\r\t""#, #""a\u0041\u00e9\u6F22z""#,
            #""\uD83D\uDE00!""#, #""\u0000""#,
        ] {
            let expected = try JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed)
            #expect(try read(text) { try $0.string() } == expected as? String)
        }
        for text in [
            "", "\"", #""open"#, #""\"#, #""\x""#, #""\u12""#, #""\u12G4""#, #""\uD83D""#, #""\uD83Dx""#,
            #""\uD83D\u0041""#, #""\uDE00""#, "\"line\nbreak\"", #""a" "b""#, "null", "1",
        ] {
            #expect(throws: EngineReader.Malformed.self) { try read(text) { try $0.string() } }
        }
    }

    @Test func integersRejectOverflowAndOtherNumbers() throws {
        #expect(try read(" 0 ") { try $0.integer(Int.self) } == 0)
        #expect(try read("-0") { try $0.integer(Int.self) } == 0)
        #expect(try read("127") { try $0.integer(Int8.self) } == 127)
        #expect(try read("-128") { try $0.integer(Int8.self) } == -128)
        #expect(try read("9223372036854775807") { try $0.integer(Int64.self) } == .max)
        #expect(try read("-9223372036854775808") { try $0.integer(Int64.self) } == .min)
        for text in ["128", "-129", "300", "01", "-", "+1", "1.0", "1e2", "1E2", "", "x", "\"1\"", "1 2"] {
            #expect(throws: EngineReader.Malformed.self) { try read(text) { try $0.integer(Int8.self) } }
        }
    }

    @Test func structureIsStrict() throws {
        func pair(_ text: String) throws -> [Int] {
            try read(text) { input in
                var result = [0, 0]
                try input.object(2) { name, value in
                    switch name {
                    case "a": result[0] = try value.integer()
                    case "b": result[1] = try value.integer()
                    default: return false
                    }
                    return true
                }
                return result
            }
        }
        #expect(try pair(#"{"a":1,"b":2}"#) == [1, 2])
        #expect(try pair(" { \"b\" : 2 ,\n\"x\":[null,true,{\"y\":[-3,\"z\"]}],\t\"a\" : 1 } ") == [1, 2])
        for text in [
            "{}", #"{"a":1}"#, #"{"a":1,"b":2,"b":3}"#, #"{"a":1,"b":2,}"#, #"{"a":1 "b":2}"#,
            #"{"a":1,"b"}"#, #"{"a":1,"b":2"#, #"{"a":1,"b":2}}"#, #"{"a":1,"b":null}"#, #"[1,2]"#,
        ] {
            #expect(throws: EngineReader.Malformed.self) { try pair(text) }
        }
        #expect(try read("[]") { try $0.strings() }.isEmpty)
        #expect(try read(#"["a","b"]"#) { try $0.strings() } == ["a", "b"])
        #expect(try read(#"{"a":"b"}"#) { try $0.dictionary() } == ["a": "b"])
        #expect(try read("null") { try $0.optional { try $0.bool() } } == nil)
        #expect(try read("false") { try $0.optional { try $0.bool() } } == false)
        for text in ["[", #"["a",]"#, #"["a" "b"]"#, "nul", "truth"] {
            #expect(throws: EngineReader.Malformed.self) { try read(text) { try $0.strings() } }
        }
        #expect(throws: EngineReader.Malformed.self) {
            try read(#"{"a":"b","a":"c"}"#) { try $0.dictionary() }
        }
        let deep = String(repeating: "[", count: 40) + String(repeating: "]", count: 40)
        #expect(throws: EngineReader.Malformed.self) { try read(deep) { try $0.skip() } }
    }

    @Test func callsReportEveryKindOfReply() throws {
        func call(_ reply: String, length: Int64? = nil) throws -> [String] {
            try EngineReader.call(
                capacity: 64, failure: SettingsError("short"),
                { output, capacity in
                    #expect(capacity == 64)
                    memcpy(output, reply, reply.utf8.count)
                    return length ?? Int64(reply.utf8.count)
                }, read: { try $0.strings() })
        }
        #expect(try call(#"["a"]"#) == ["a"])
        #expect(throws: EngineReader.Malformed.self) { try call(#"["a"]x"#) }
        for length in [Int64(0), 65, -65, .min, .max] {
            #expect { try call("[]", length: length) } throws: { $0.localizedDescription == "short" }
        }
        #expect { try call("No.", length: -3) } throws: { $0.localizedDescription == "No." }
    }

    /// Compare every field with an independent parse of the same reply.
    @Test func engineRepliesMatchFoundation() throws {
        func reply(
            _ input: Data, _ call: (UnsafePointer<UInt8>?, Int, UnsafeMutablePointer<UInt8>?, Int) -> Int64
        ) throws -> [String: Any] {
            var output = [UInt8](repeating: 0, count: 1_048_576)
            let count = input.withUnsafeBytes {
                call($0.bindMemory(to: UInt8.self).baseAddress, $0.count, &output, output.count)
            }
            try #require(
                count > 0 && blood_last_trap_code() == 0,
                "\(String(decoding: output.prefix(Int(clamping: count.magnitude)), as: UTF8.self))")
            return try #require(
                try JSONSerialization.jsonObject(with: Data(output[..<Int(count)])) as? [String: Any])
        }
        func plain(_ key: Shortcut) -> NSDictionary {
            [
                "command": key.command, "title": key.title, "group": key.group, "keys": key.keys,
                "mode": key.mode, "then": key.then,
            ]
        }

        let custom = """
            {"version":1,"gap":7,"margin":-0,"smart":true,"modifier":"ctrl+cmd",
            "workspaces":[{"name":"C\\u00f3de \\"1\\" \\\\ 😀","layout":"grid","ratio":55}],
            "rules":[{"bundleID":"a.b","behavior":"float","workspace":null},
            {"bundleID":"c.d","behavior":"tile","workspace":3}],
            "bindings":[{"command":"focus left","keys":"off"}]}
            """
        for text in ["{}", custom] {
            let data = Data(text.utf8)
            let raw = try reply(data, rt_preferences)
            let value = try ResolvedSettings.parse(data)
            #expect(value.shortcuts.map(plain) == raw["shortcuts"] as? [NSDictionary])
            let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value.config))
            var expected = try #require(raw["config"] as? [String: Any])
            // Foundation leaves out a missing workspace. The engine writes null.
            expected["rules"] = (expected["rules"] as? [[String: Any]])?.map {
                $0.filter { !($0.value is NSNull) }
            }
            #expect(encoded as? NSDictionary == expected as NSDictionary)
        }

        let profile = Data(
            """
            persistent-workspaces = ["1", "Mail \\"x\\""]
            on-focus-changed = ["move-mouse window-lazy-center"]
            gaps.inner.horizontal = [{ monitor.main = 4 }, 9]
            gaps.outer.top = 12
            [workspace-to-monitor-force-assignment]
            1 = ["main", "^built-in.*$"]
            [mode.main.binding]
            alt-h = ["focus left", "mode resize"]
            [mode.resize.binding]
            esc = "mode main"
            [[on-window-detected]]
            if.app-id = "com.apple.mail"
            run = ["layout floating", "move-node-to-workspace 1"]
            """.utf8)
        let raw = try reply(profile, rt_aero_profile)
        let value = try AeroProfile.parse(profile)
        #expect(raw.count == 27)
        #expect(value.shortcuts.map(plain) == raw["shortcuts"] as? [NSDictionary])
        #expect(value.names == raw["names"] as? [String] && value.modes == raw["modes"] as? [String])
        #expect(value.aliases == raw["aliases"] as? [String: String])
        #expect(value.onFocus == raw["on_focus"] as? [String] && value.onMode == raw["on_mode"] as? [String])
        #expect(value.onStart == raw["on_start"] as? [String] && value.warnings == raw["warnings"] as? [String])
        for (name, number) in [
            ("inner", value.inner), ("vertical", Int64(value.vertical)), ("left", value.left),
            ("right", Int64(value.right)), ("top", Int64(value.top)), ("bottom", Int64(value.bottom)),
            ("padding", Int64(value.padding)),
        ] { #expect((raw[name] as? NSNumber)?.int64Value == number, "\(name)") }
        for (name, text) in [
            ("orientation", value.orientation), ("root", value.root), ("preset", value.preset),
            ("mouse", value.mouse),
        ] { #expect(raw[name] as? String == text, "\(name)") }
        for (name, flag) in [
            ("unhide", value.unhide), ("flatten", value.flatten), ("opposite", value.opposite),
            ("watch", value.watch), ("focus_mouse", value.focusMouse),
        ] { #expect(raw[name] as? Bool == flag, "\(name)") }
        let pins = value.pins.map { ["workspace": $0.workspace, "patterns": $0.patterns] as NSDictionary }
        #expect(!pins.isEmpty && pins == raw["pins"] as? [NSDictionary])
        let gaps = value.overrides.map {
            ["monitor": $0.monitor, "key": $0.key, "value": Int($0.value)] as NSDictionary
        }
        #expect(!gaps.isEmpty && gaps == raw["overrides"] as? [NSDictionary])
        let routes = try #require(raw["routes"] as? [[String: Any]])
        #expect(!routes.isEmpty && routes.count == value.routes.count)
        for (item, route) in zip(routes, value.routes) {
            #expect(
                item["bundle"] as? String == route.bundle && item["workspace"] as? String == route.workspace)
            #expect(
                item["floating"] as? Bool == route.floating && item["set_layout"] as? Bool == route.setLayout)
            #expect(item["more"] as? Bool == route.more)
            #expect((item["conditions"] as? [Any])?.count == route.conditions.count)
        }
    }
}
