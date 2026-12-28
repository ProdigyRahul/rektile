import CoreAudio
import Foundation

/// Explicit volume commands only. Preview and tests never write to a
/// physical device. Fixed-output devices may expose no scalar or mute.
enum OutputVolume {
    enum Adjustment: Equatable {
        case set(Float)
        case step(Float)
        case mute(Bool?)
        case invalid

        init(_ args: [String]) {
            let words = args.filter { $0 != "--no-gui" }
            switch words {
            case ["volume", "up"]: self = .step(0.0625)
            case ["volume", "down"]: self = .step(-0.0625)
            case ["volume", "mute-on"]: self = .mute(true)
            case ["volume", "mute-off"]: self = .mute(false)
            case ["volume", "mute-toggle"]: self = .mute(nil)
            default:
                guard words.count == 3, words[1] == "set", let n = Int(words[2]), (0...100).contains(n)
                else {
                    self = .invalid
                    return
                }
                self = .set(Float(n) / 100)
            }
        }
    }

    static func perform(_ action: Adjustment) throws {
        var defaultDevice = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &defaultDevice,
                0, nil, &size, &device) == noErr
        else { throw EngineError.unavailable }
        var mute = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        var volume = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
        switch action {
        case .invalid: throw EngineError.invalidCommand
        case .mute(let explicit):
            var flag: UInt32 = 0
            guard AudioObjectGetPropertyData(device, &mute, 0, nil, &size, &flag) == noErr else {
                throw EngineError.unavailable
            }
            flag = (explicit ?? (flag == 0)) ? 1 : 0
            guard AudioObjectSetPropertyData(device, &mute, 0, nil, size, &flag) == noErr else {
                throw EngineError.unavailable
            }
        case .set(let n), .step(let n):
            var scalar: Float32 = 0
            guard AudioObjectGetPropertyData(device, &volume, 0, nil, &size, &scalar) == noErr else {
                throw EngineError.unavailable
            }
            if case .step = action { scalar = min(1, max(0, scalar + n)) } else { scalar = n }
            guard AudioObjectSetPropertyData(device, &volume, 0, nil, size, &scalar) == noErr else {
                throw EngineError.unavailable
            }
            if AudioObjectHasProperty(device, &mute) {
                var flag: UInt32 = scalar == 0 ? 1 : 0
                _ = AudioObjectSetPropertyData(device, &mute, 0, nil, size, &flag)
            }
        }
    }
}
