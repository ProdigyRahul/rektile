import CoreGraphics
import Foundation

/// How the windows were arranged with each set of displays. It lasts as long
/// as Rektile runs, because the windows are only known by identity until then.
struct DisplayArrangements {
    /// Displays wake up and connect one at a time. A shorter state is only a
    /// stage of that, and not something the user has left behind.
    var settled = Duration.seconds(15)
    private static let limit = 8

    private struct Place: Hashable {
        let identity: String
        let frame: [Int]

        init(_ display: Display) {
            identity = display.identity
            let rect = display.bounds
            frame = [rect.minX, rect.minY, rect.width, rect.height].map { Int($0) }
        }
    }

    private struct Saved {
        let places: Set<Place>
        let identities: [UInt64: String]
        let engine: Engine
    }

    private var saved: [Saved] = []
    private var since = ContinuousClock.now

    static func same(_ a: [Display], _ b: [Display]) -> Bool {
        Set(a.map(Place.init)) == Set(b.map(Place.init))
    }

    /// Keeps the arrangement that is being left, and returns the current
    /// windows in the one that belongs to the new displays, if there is one.
    mutating func change(
        from old: [Display], to new: [Display], leaving engine: Engine, now: ContinuousClock.Instant = .now
    ) -> Engine? {
        guard !old.isEmpty, !new.isEmpty, !Self.same(old, new) else { return nil }
        if now - since >= settled {
            let places = Set(old.map(Place.init))
            saved.removeAll { $0.places == places }
            saved.append(
                Saved(
                    places: places,
                    identities: Dictionary(old.map { ($0.id, $0.identity) }, uniquingKeysWith: { a, _ in a }),
                    engine: engine))
            if saved.count > Self.limit { saved.removeFirst() }
        }
        since = now
        let places = Set(new.map(Place.init))
        guard let match = saved.last(where: { $0.places == places }) else { return nil }
        // A display can come back with another number.
        let numbers = Dictionary(new.map { ($0.identity, $0.id) }, uniquingKeysWith: { a, _ in a })
        return engine.arranged(as: match.engine, displays: match.identities.compactMapValues { numbers[$0] })
    }
}

extension Engine {
    /// The same settings with the workspaces, tiles and displays of `saved`.
    /// The next observation drops closed windows and admits new ones.
    fileprivate func arranged(as saved: Engine, displays numbers: [UInt64: UInt64]) -> Engine? {
        guard names.starts(with: saved.names) else { return nil }
        var next = self
        next.take(saved, displays: numbers)
        return next
    }

    /// Windows that this arrangement knows get their place in it. Others
    /// stay on the workspace where they are in `current`.
    func placing(_ seen: [ObservedWindow], from current: Engine) -> [ObservedWindow] {
        let known = Dictionary(tiles.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let present = Dictionary(current.tiles.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return seen.map { window in
            var window = window
            if let tile = known[window.id] {
                if tile.floating { window.frame = tile.home }
            } else if let tile = present[window.id] {
                window.route = tile.page
                window.floating = tile.floating
                window.ruled = true
            }
            return window
        }
    }
}
