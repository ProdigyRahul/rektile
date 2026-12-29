import AppKit
import Carbon.HIToolbox

/// Physical ANSI positions, matching the command labels in the editor.
/// Register only the requested combinations. We never install a key tap.
struct Chord: Equatable, Hashable {
    private static let physicalKeys: [String: UInt32] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8,
        "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "equal": 24, "9": 25,
        "7": 26, "minus": 27, "8": 28, "0": 29, "rightbracket": 30, "o": 31, "u": 32,
        "leftbracket": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "quote": 39,
        "k": 40, "semicolon": 41, "backslash": 42, "comma": 43, "slash": 44, "n": 45, "m": 46,
        "period": 47, "tab": 48, "space": 49, "grave": 50, "escape": 53,
        "backspace": 51, "forwarddelete": 117, "pageup": 116, "pagedown": 121, "home": 115, "end": 119,
        "sectionsign": 10, "keypadclear": 71, "keypaddecimalmark": 65, "keypaddivide": 75, "keypadenter": 76,
        "keypadequal": 81, "keypadminus": 78, "keypadmultiply": 67, "keypadplus": 69,
        "keypad0": 82, "keypad1": 83, "keypad2": 84, "keypad3": 85, "keypad4": 86,
        "keypad5": 87, "keypad6": 88, "keypad7": 89, "keypad8": 91, "keypad9": 92,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111, "f13": 105, "f14": 107, "f15": 113,
        "f16": 106, "f17": 64, "f18": 79, "f19": 80, "f20": 90,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]
    private static let glyphs: [String: String] = [
        "ctrl": "⌃", "alt": "⌥", "shift": "⇧", "cmd": "⌘", "return": "↩", "tab": "⇥",
        "backslash": "\\", "slash": "/", "equal": "=", "minus": "−", "space": "Space", "escape": "Esc",
        "period": ".", "comma": ",", "semicolon": ";", "leftbracket": "[", "rightbracket": "]",
        "backspace": "⌫", "forwarddelete": "⌦", "pageup": "⇞", "pagedown": "⇟", "home": "↖", "end": "↘",
        "quote": "'", "grave": "`", "left": "←", "right": "→", "up": "↑", "down": "↓",
    ]
    private static let modifiers: [(String, NSEvent.ModifierFlags, UInt32)] = [
        ("ctrl", .control, UInt32(controlKey)), ("alt", .option, UInt32(optionKey)),
        ("shift", .shift, UInt32(shiftKey)), ("cmd", .command, UInt32(cmdKey)),
    ]

    let code: UInt32
    let flags: UInt32
    let name: String
    var labels: [String] { Self.labels(name) }
    var display: String { labels.joined() }

    static func modifiers(of keys: String) -> NSEvent.ModifierFlags {
        let parts = keys.split(separator: "+").dropLast()
        return modifiers.reduce(into: []) { if parts.contains(Substring($1.0)) { $0.insert($1.1) } }
    }

    static func labels(_ keys: String) -> [String] {
        if keys == "off" { return [] }
        return keys.split(separator: "+").map { glyphs[String($0)] ?? $0.uppercased() }
    }

    init?(_ name: String, modal: Bool = false) {
        let parts = name.components(separatedBy: "+")
        guard let key = parts.last, let code = Self.physicalKeys[key] else { return nil }
        var mask: UInt32 = 0
        for part in parts.dropLast() {
            guard let modifier = Self.modifiers.first(where: { $0.0 == part }) else { return nil }
            mask |= modifier.2
        }
        // A function key types nothing, so it needs no modifier.
        let function = key.hasPrefix("f") && Int(key.dropFirst()) != nil
        guard modal || function || mask & ~UInt32(shiftKey) != 0 else { return nil }
        self.code = code
        self.flags = mask
        self.name = name
    }

    init?(keyCode: UInt16, flags: NSEvent.ModifierFlags, modal: Bool = false) {
        guard let key = Self.physicalKeys.first(where: { $0.value == keyCode })?.key else { return nil }
        let modifiers = Self.modifiers.filter { flags.contains($0.1) }.map(\.0)
        self.init((modifiers + [key]).joined(separator: "+"), modal: modal)
    }
}

@MainActor
final class Hotkeys {
    private static let signature: UInt32 = 0x524B_544C
    private var handler: EventHandlerRef?
    // Queued events retain their original Carbon ID across a mode change.
    private var nextID: UInt32 = 1
    private var registrations: [EventHotKeyRef] = []
    private var actions: [UInt32: Shortcut] = [:]
    var onBinding: ((Shortcut) -> Void)?
    var onRelease: ((Shortcut) -> Void)?

    func replace(_ shortcuts: [Shortcut]) -> [String] {
        stop()
        let spec = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let result = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let error = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard error == noErr else { return error }
                let released = GetEventKind(event) == UInt32(kEventHotKeyReleased)
                let registry = Unmanaged<Hotkeys>.fromOpaque(context).takeUnretainedValue()
                return MainActor.assumeIsolated {
                    guard id.signature == Hotkeys.signature, let action = registry.actions[id.id] else {
                        return OSStatus(eventNotHandledErr)
                    }
                    if released { registry.onRelease?(action) } else { registry.onBinding?(action) }
                    return noErr
                }
            },
            spec.count, spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { return ["Global shortcuts"] }

        var conflicts: [String] = []
        for shortcut in shortcuts where shortcut.keys != "off" {
            guard let chord = Chord(shortcut.keys, modal: shortcut.mode != "main") else {
                conflicts.append(shortcut.title)
                continue
            }
            var ref: EventHotKeyRef?
            let identifier = EventHotKeyID(signature: Self.signature, id: nextID)
            nextID &+= 1
            let status = RegisterEventHotKey(
                chord.code, chord.flags, identifier, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                registrations.append(ref)
                actions[identifier.id] = shortcut
            } else {
                conflicts.append(shortcut.title)
            }
        }
        return conflicts
    }

    func stop() {
        for ref in registrations { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        registrations.removeAll()
        actions.removeAll()
    }
}
