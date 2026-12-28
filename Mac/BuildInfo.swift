import Foundation

enum BuildInfo {
    #if DEBUG
        static let debug = true
    #else
        static let debug = false
    #endif

    static let name = debug ? "Rektile Debug" : "Rektile"
    static let directory = debug ? "rektile-debug" : "rektile"
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "local"
    }
    static var label: String {
        "\(name) \(version) (\(build))"
    }
}
