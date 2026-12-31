import Foundation

// The pure rules behind "nothing is ever lost and a removal never comes back". No disk here: the Store calls
// these and they are tested. Removed records keep their tombstone for good.

public extension ReuseData {
    /// How many of every kind, for proving a copy or a file.
    struct Counts: Equatable, Sendable { public var things = 0, finds = 0, sites = 0, marks = 0, sales = 0, buyers = 0, photos = 0, unreadable = 0, unknown = 0 }
    var counts: Counts {
        Counts(things: things.count, finds: finds.count, sites: sites.count, marks: marks.count, sales: sales.count, buyers: buyers.count, photos: photos.count,
               unreadable: unreadableThings.count + unreadableFinds.count + unreadableSites.count + unreadableMarks.count + unreadableSales.count + unreadableBuyers.count + unreadablePhotos.count, unknown: extra.count)
    }
    /// No record of any kind. A file that holds nothing is never written: it could only ever replace something.
    var holdsNothing: Bool { counts == Counts() }
    var isEmpty: Bool { holdsNothing }
}

public enum DataGuard {
    public struct Restored: Equatable {
        public var data: ReuseData
        public var removed: Int
        public var broughtBack: Int
    }

    /// Everything as it was in a safety copy, in a form that HOLDS on every device: restored records are stamped
    /// "now", and what exists now but not in the copy is removed with a tombstone, never silently.
    public static func restored(copy: ReuseData, current: ReuseData, now: Date = .stamp) -> Restored {
        var out = copy
        var removed = 0, back = 0
        func go<T: Record>(_ path: WritableKeyPath<ReuseData, [T]>) {
            var list = copy[keyPath: path]
            let inCopy = Set(list.map(\.id))
            let old = Dictionary(current[keyPath: path].map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for i in list.indices { list[i] = list[i].stampedWhole(over: old[list[i].id], now: now); if !list[i].isRemoved { back += 1 } }
            for var r in current[keyPath: path] where !inCopy.contains(r.id) {
                if !r.isRemoved { removed += 1; r.meta.deletedAt = now }
                r.meta.move(to: now)
                list.append(r)
            }
            out[keyPath: path] = list
        }
        go(\.things); go(\.finds); go(\.sites); go(\.marks); go(\.sales); go(\.buyers); go(\.photos)
        let both = ReuseData.merged(current, copy)
        out.unreadableThings = both.unreadableThings; out.unreadableFinds = both.unreadableFinds; out.unreadableSites = both.unreadableSites; out.unreadableMarks = both.unreadableMarks
        out.unreadableSales = both.unreadableSales; out.unreadableBuyers = both.unreadableBuyers; out.unreadablePhotos = both.unreadablePhotos
        out.format = both.format; out.least = both.least; out.extra = both.extra
        return Restored(data: out, removed: removed, broughtBack: back)
    }

    /// The proof before a file is written: the bytes decode again and hold the same number of every kind.
    public static func bytesHold(_ bytes: Data, _ data: ReuseData) -> Bool {
        guard let back = try? JSONDecoder.app.decode(ReuseData.self, from: bytes) else { return false }
        return back.counts == data.counts
    }
}
