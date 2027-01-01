import Foundation

// The way into PARAGON. The app only ever ADDS a line to PARAGON's waiting list (the one its own Share button uses);
// PARAGON files it itself the next time it opens. The app never opens or changes a note.

/// PARAGON's own list of live projects (`share-projects.json` in its shared folder), the one changed last first.
public struct ParagonProjects: Codable, Equatable, Sendable {
    public struct Project: Codable, Equatable, Identifiable, Hashable, Sendable {
        public var id: String; public var title: String
        public init(id: String, title: String) { self.id = id; self.title = title }
    }
    public var projects: [Project]
    public init(projects: [Project]) { self.projects = projects }
    public static let fileName = "share-projects.json"
    public static func read(_ data: Data?) -> [Project] {
        guard let data, let list = try? JSONDecoder().decode(ParagonProjects.self, from: data) else { return [] }
        return list.projects.filter { isID($0.id) && !$0.title.trimmed.isEmpty }
    }
    /// What the project list offers: "none" first, then a project chosen earlier that this device no longer lists
    /// (finished in PARAGON, or chosen on another device), then the live ones in PARAGON's order.
    public static func choices(_ projects: [Project], chosen: String?, title: String) -> [Project] {
        var out = [Project(id: "", title: "None, tasks go to the Inbox")]
        if let chosen, !chosen.isEmpty, !projects.contains(where: { $0.id == chosen }) { out.append(Project(id: chosen, title: title.isEmpty ? "Chosen earlier" : title)) }
        return out + projects
    }
    /// "p-" and twelve hex letters.
    public static func isID(_ id: String) -> Bool {
        id.hasPrefix("p-") && id.count == 14 && id.dropFirst(2).allSatisfy { "0123456789abcdef".contains($0) }
    }
}

/// One waiting line, written exactly the way PARAGON reads it (its `CaptureItem`).
public struct ParagonLine: Codable, Equatable, Sendable {
    public enum Target: Codable, Equatable, Sendable { case inbox, today, note(path: String) }
    public var id: UUID
    public var text: String
    public var url: URL?
    public var target: Target
    public var asTask: Bool
    public var createdAt: Date
    public var targetID: String?
    /// The line's own mark: the same task handed over twice is added once.
    public var key: String?
    enum CodingKeys: String, CodingKey { case id, text, url, target, asTask, createdAt, targetID, key }
    public static let fileName = "capture-outbox.jsonl"

    public init(text: String, link: String, projectID: String?, key: String, now: Date = Date()) {
        id = UUID(); self.text = ParagonLine.oneLine(text); url = Web.url(link); target = .inbox; asTask = true; createdAt = now
        targetID = projectID.flatMap { ParagonProjects.isID($0) ? $0 : nil }; self.key = key
    }
    /// The line as it goes into the file, with its line break.
    public func bytes() throws -> Data {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        return try e.encode(self) + Data([0x0A])
    }
    static func oneLine(_ t: String) -> String { t.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    /// The words a task starts with; he can change them before it is sent.
    public static func suggestion(for hit: Hit, site: String) -> String {
        let money = hit.price.map(Money.text) ?? hit.bid.map { "bid " + Money.text($0) }
        return ["Look at \(hit.title)", money, site].compactMap { $0 }.joined(separator: ", ")
    }
}

public enum Money {
    /// "7 900 kr", never broken over two lines.
    public static func text(_ kr: Int) -> String {
        let digits = String(abs(kr)); var out = ""
        for (i, c) in digits.enumerated() { if i > 0, (digits.count - i) % 3 == 0 { out += "\u{00A0}" }; out.append(c) }
        return (kr < 0 ? "−" : "") + out + "\u{00A0}kr"
    }
    /// What he typed as a number: "7 900", "7900 kr", "7.900". nil when it holds none.
    public static func read(_ text: String) -> Int? {
        // "7900,50": what stands after the last comma or point is öre when it is one or two digits ("7.900" is not).
        let whole = text.trimmed.replacingOccurrences(of: #"[.,]\d{1,2}(?=\D*$)"#, with: "", options: .regularExpression)
        let d = whole.filter { $0.isASCII && $0.isNumber }
        return d.isEmpty || d.count > 9 ? nil : Int(d)
    }
}
