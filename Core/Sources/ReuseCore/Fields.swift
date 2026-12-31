import Foundation

// "Two devices, both changes kept" (0.3): every record remembers WHEN each of its fields was changed (`meta.fields`),
// and two versions of a record are put together field by field. A field without a time was last changed by a device on
// an older version, or never: between two of those the newer record wins, exactly as before.

public extension Record {
    /// Its stored fields as they stand in the file, without its id and its meta.
    var parts: [String: JSONValue] {
        guard let d = try? JSONEncoder.line.encode(self), case .object(var o)? = try? JSONDecoder().decode(JSONValue.self, from: d) else { return [:] }
        o["id"] = nil; o["meta"] = nil
        return o
    }
    /// This version, changed just now from `old`: the fields that differ get the time of now. A clock that runs behind
    /// never makes a change look older than the one it was made on.
    func stamped(from old: Self?, now: Date = .stamp) -> Self {
        var r = self
        let at = old.map { max(now, $0.meta.modifiedAt.addingTimeInterval(0.001).toMillisecond) } ?? now
        let mine = parts, before = old?.parts ?? [:]
        if let old {
            var m = old.meta; m.move(to: at)
            r.meta.fields = m.fields.merging(meta.fields) { max($0, $1) }
        }
        for k in Set(mine.keys).union(before.keys) where mine[k] != before[k] { r.meta.fields[k] = at }
        r.meta.modifiedAt = at; r.meta.stampedAt = at
        return r
    }
    /// Every field counts as changed now: what is put back from a safety copy holds against any device.
    func stampedWhole(over old: Self?, now: Date) -> Self {
        var r = self
        for k in Set(parts.keys).union(old?.parts.keys ?? [:].keys).union(old?.meta.fields.keys ?? [:].keys) { r.meta.fields[k] = now }
        r.meta.fields[Meta.all] = now
        r.meta.modifiedAt = now; r.meta.stampedAt = now
        return r
    }
}

/// `winner` is the newer record. When a device on 0.2 made it, it stays whole, as 0.2 itself does it. Else: of each field the later change stays; whether the record is removed is the newer one's word.
func mergedFields<T: Record>(_ winner: T, _ other: T) -> T {
    guard !winner.meta.isOldChange else { return winner }
    let a = winner.parts, b = other.parts
    var out = a, times = winner.meta.fields
    let whole = [winner.meta.fields[Meta.all], other.meta.fields[Meta.all]].compactMap { $0 }.max()
    // With a time for "all fields" on either side, every field needs its own answer; else only those with a time.
    let keys = whole == nil ? Set(other.meta.fields.keys) : Set(a.keys).union(b.keys).union(times.keys).union(other.meta.fields.keys).subtracting([Meta.all])
    for k in keys {
        let mine = winner.meta.changed(k), its = other.meta.changed(k)
        if (its ?? .distantPast) > (mine ?? .distantPast) { times[k] = its; out[k] = b[k] } else if let mine { times[k] = mine }
    }
    times[Meta.all] = whole
    guard times != winner.meta.fields || out != a else { return winner }
    var meta = winner.meta
    meta.fields = times
    // Neither device has seen this mixture yet: it is newer than both, also for a device on an older version.
    // Also when only a time was taken over: two texts with one moment would be rewritten by 0.2 and 0.3 in turns.
    meta.modifiedAt = max(winner.meta.modifiedAt, other.meta.modifiedAt).addingTimeInterval(0.001).toMillisecond; meta.stampedAt = meta.modifiedAt
    out["id"] = .string(winner.id)
    guard let d = try? JSONEncoder.line.encode(meta), let m = try? JSONDecoder().decode(JSONValue.self, from: d) else { return winner }
    out["meta"] = m
    return JSONValue.object(out).decoded(T.self) ?? winner
}

public extension Record {
    /// `now` with only what he changed on a page: the fields in which `edited` differs from `start`, how the page opened.
    static func adopting(_ edited: Self, since start: Self, onto now: Self) -> Self {
        let a = start.parts, b = edited.parts
        var out = now.parts
        for k in Set(a.keys).union(b.keys) where a[k] != b[k] { out[k] = b[k] }
        out["id"] = .string(now.id)
        guard let d = try? JSONEncoder.line.encode(now.meta), let m = try? JSONDecoder().decode(JSONValue.self, from: d) else { return edited }
        out["meta"] = m
        return JSONValue.object(out).decoded(Self.self) ?? edited
    }
}

/// One removal, with everything that went with it: an item and its ads carry the very same moment.
public struct Removal: Identifiable, Equatable, Sendable {
    public var at: Date
    public var title: String
    public var things: Int, finds: Int, sites: Int
    public var sales = 0, buyers = 0, photos = 0
    public var id: Date { at }
}
public extension ReuseData {
    /// What was removed and can be put back, the newest first.
    var removals: [Removal] {
        var out: [Date: Removal] = [:]
        func note(_ at: Date?, _ title: String, _ add: (inout Removal) -> Void, first: Bool) {
            guard let at else { return }
            var r = out[at] ?? Removal(at: at, title: "", things: 0, finds: 0, sites: 0)
            if r.title.isEmpty || first && r.things == 0 && r.sales == 0 { r.title = title }
            add(&r); out[at] = r
        }
        for t in things where !t.isBlank { note(t.meta.deletedAt, t.title, { $0.things += 1 }, first: true) }
        for f in finds { note(f.meta.deletedAt, f.title.trimmed.isEmpty ? "Ad without a name" : f.title, { $0.finds += 1 }, first: false) }
        for s in sites { note(s.meta.deletedAt, s.name, { $0.sites += 1 }, first: false) }
        for s in sales where !s.isBlank { note(s.meta.deletedAt, s.name, { $0.sales += 1 }, first: true) }
        for b in buyers { note(b.meta.deletedAt, b.title, { $0.buyers += 1 }, first: false) }
        for p in photos { note(p.meta.deletedAt, "Photo: " + p.kind.title, { $0.photos += 1 }, first: false) }
        return out.values.sorted { $0.at > $1.at }
    }
    /// Puts back everything of one removal. An ad whose item was removed another time brings its item with it.
    mutating func putBack(_ at: Date, now: Date = .stamp) {
        func back<T: Record>(_ r: inout T) { r.meta.move(to: max(now, r.meta.modifiedAt.addingTimeInterval(0.001).toMillisecond)); r.meta.deletedAt = nil }
        var owners = Set<String>()
        for i in finds.indices where finds[i].meta.deletedAt == at { back(&finds[i]); owners.insert(finds[i].thingID) }
        for i in things.indices where things[i].meta.deletedAt == at || (things[i].isRemoved && owners.contains(things[i].id)) { back(&things[i]) }
        for i in sites.indices where sites[i].meta.deletedAt == at { back(&sites[i]) }
        for i in marks.indices where marks[i].meta.deletedAt == at { back(&marks[i]) }
        for i in buyers.indices where buyers[i].meta.deletedAt == at { back(&buyers[i]); owners.insert(buyers[i].saleID) }
        for i in photos.indices where photos[i].meta.deletedAt == at { back(&photos[i]); owners.insert(photos[i].saleID) }
        for i in sales.indices where sales[i].meta.deletedAt == at || (sales[i].isRemoved && owners.contains(sales[i].id)) { back(&sales[i]) }
    }
    /// Removes records with one and the same moment, so they can be put back together.
    mutating func remove(things t: Set<String> = [], finds f: Set<String> = [], sites s: Set<String> = [], sales sa: Set<String> = [], buyers b: Set<String> = [], photos p: Set<String> = [], now: Date = .stamp) {
        func gone<T: Record>(_ r: inout T) { r.meta.deletedAt = now; r.meta.move(to: max(now, r.meta.modifiedAt.addingTimeInterval(0.001).toMillisecond)) }
        for i in things.indices where t.contains(things[i].id) && !things[i].isRemoved { gone(&things[i]) }
        for i in finds.indices where (f.contains(finds[i].id) || t.contains(finds[i].thingID)) && !finds[i].isRemoved { gone(&finds[i]) }
        for i in sites.indices where s.contains(sites[i].id) && !sites[i].isRemoved { gone(&sites[i]) }
        for i in marks.indices where t.contains(marks[i].thingID) && !marks[i].isRemoved { gone(&marks[i]) }
        for i in sales.indices where sa.contains(sales[i].id) && !sales[i].isRemoved { gone(&sales[i]) }
        for i in buyers.indices where (b.contains(buyers[i].id) || sa.contains(buyers[i].saleID)) && !buyers[i].isRemoved { gone(&buyers[i]) }
        for i in photos.indices where (p.contains(photos[i].id) || sa.contains(photos[i].saleID)) && !photos[i].isRemoved { gone(&photos[i]) }
    }
}
