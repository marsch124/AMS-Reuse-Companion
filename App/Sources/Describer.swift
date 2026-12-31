import Foundation
import FoundationModels
import ReuseCore

/// Reads the model, year and wishes out of his own words, with Apple's model on the device. Nothing leaves the device.
/// Only words he really wrote are taken over.
enum Describer {
    @Generable struct Parts {
        @Guide(description: "Brand and model exactly as written, or empty") var model: String
        @Guide(description: "The oldest year of making that is wanted, or 0") var year: Int
        @Guide(description: "Other wishes exactly as written, separated by commas, or empty") var wishes: String
    }
    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable && !Store.isDemo && !Store.isUITesting }

    static func read(_ text: String) async -> (model: String, year: Int?, wishes: String)? {
        let session = LanguageModelSession(instructions: "You pick facts out of a short description of a second-hand item someone wants to buy. Copy words exactly. Never add anything that is not in the text.")
        guard let p = try? await session.respond(to: String(text.prefix(1500)), generating: Parts.self).content else { return nil }
        let own = Set(tokens(text))
        func kept(_ s: String) -> String { !s.trimmed.isEmpty && tokens(s).allSatisfy(own.contains) ? s.trimmed : "" }
        let wishes = p.wishes.split(separator: ",").map { kept(String($0)) }.filter { !$0.isEmpty }.joined(separator: ", ")
        return (kept(p.model), (1900...2100).contains(p.year) && own.contains(String(p.year)) ? p.year : nil, wishes)
    }
    @Generable struct Ad {
        @Guide(description: "The title in Swedish") var title: String
        @Guide(description: "The whole text in Swedish, with the same line breaks") var text: String
    }
    static var canWriteSwedish: Bool { isAvailable && SystemLanguageModel.default.supportsLocale(Locale(identifier: "sv_SE")) }
    /// The ad with its last foreign words in Swedish. Thrown away when a number went missing or was invented.
    static func swedish(title: String, text: String) async -> (title: String, text: String)? {
        guard text.count < 2500 else { return nil }
        let session = LanguageModelSession(instructions: "You translate a private second-hand ad into plain Swedish. Keep names, brands, models, sizes, numbers and line breaks exactly. Swedish parts stay as they are. Add nothing and leave nothing out.")
        guard let p = try? await session.respond(to: "Title: \(title)\n\nText:\n\(text)", generating: Ad.self).content else { return nil }
        func numbers(_ s: String) -> [String] { s.split { !$0.isNumber }.map(String.init).sorted() }
        guard !p.title.trimmed.isEmpty, !p.text.trimmed.isEmpty, numbers(p.title) == numbers(title), numbers(p.text) == numbers(text) else { return nil }
        return (p.title.trimmed, p.text.trimmed)
    }
    private static func tokens(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
}
