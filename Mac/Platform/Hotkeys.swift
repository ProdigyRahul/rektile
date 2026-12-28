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
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]
    private static let glyphs: [String: String] = [
        "ctrl": "⌃", "alt": "⌥", "shift": "⇧", "cmd": "⌘", "return": "↩", "tab": "⇥",
        "backslash": "\\", "slash": "/", "equal": "=", "minus": "−", "space": "Space", "escape": "Esc",
        "period": ".", "comma": ",", "semicolon": ";", "leftbracket": "[", "rightbracket": "]",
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

    static func labels(_ keys: String) -> [String] {
        if keys == "off" { return [] }
        return keys.split(separator: "+").map { glyphs[String($0)] ?? $0.uppercased() }
    }

    init?(_ name: String) {
        let parts = name.components(separatedBy: "+")
        guard let key = parts.last, let code = Self.physicalKeys[key] else { return nil }
        var mask: UInt32 = 0
        for part in parts.dropLast() {
            guard let modifier = Self.modifiers.first(where: { $0.0 == part }) else { return nil }
            mask |= modifier.2
        }
        guard mask & ~UInt32(shiftKey) != 0 else { return nil }
        self.code = code
        self.flags = mask
        self.name = name
    }

    init?(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        guard let key = Self.physicalKeys.first(where: { $0.value == keyCode })?.key else { return nil }
        let modifiers = Self.modifiers.filter { flags.contains($0.1) }.map(\.0)
        self.init((modifiers + [key]).joined(separator: "+"))
    }
}

@MainActor
final class Hotkeys {
    private static let signature: UInt32 = 0x524B_544C
    private var handler: EventHandlerRef?
    private var registrations: [EventHotKeyRef] = []
    private var actions: [UInt32: String] = [:]
    var onCommand: ((String) -> Void)?

    func replace(_ shortcuts: [Shortcut]) -> [String] {
        stop()
        var spec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let error = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard error == noErr else { return error }
                let registry = Unmanaged<Hotkeys>.fromOpaque(context).takeUnretainedValue()
                return MainActor.assumeIsolated {
                    guard id.signature == Hotkeys.signature, let action = registry.actions[id.id] else {
                        return OSStatus(eventNotHandledErr)
                    }
                    registry.onCommand?(action)
                    return noErr
                }
            },
            1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard result == noErr else { return ["Global shortcuts"] }

        var conflicts: [String] = []
        for (index, shortcut) in shortcuts.enumerated() where shortcut.keys != "off" {
            guard let chord = Chord(shortcut.keys) else {
                conflicts.append(shortcut.title)
                continue
            }
            var ref: EventHotKeyRef?
            let identifier = EventHotKeyID(signature: Self.signature, id: UInt32(index + 1))
            let status = RegisterEventHotKey(
                chord.code, chord.flags, identifier, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                registrations.append(ref)
                actions[identifier.id] = shortcut.command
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
