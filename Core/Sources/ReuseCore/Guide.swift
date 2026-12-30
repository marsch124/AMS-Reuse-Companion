import Foundation

// "How it works" as data, so a test can check it (one short sentence per line, 2–5 lines a part). A line describes only
// what is on a screen in this version. 0.1 has words and signs; pictures follow (paused for every app until 31 Dec 2026).
public enum Guide {
    public static let appVersion = "0.1"
    public struct Sign: Sendable, Equatable, Identifiable { public let id, symbol, hex, name, meaning: String }
    public struct Part: Sendable, Equatable, Identifiable { public let id, title, symbol, hex: String; public let lines: [String] }

    public static let parts: [Part] = [
        Part(id: "item", title: "Item", symbol: "tag.fill", hex: Paint.indigo, lines: [
            "Say what you want; a model gives the best search.",
            "The line under the fields shows the words that are searched.",
            "Items holds everything you are looking for.",
        ]),
        Part(id: "sites", title: "Where to look", symbol: "globe", hex: Paint.sky, lines: [
            "Tradera's ads show in the app once you have typed its free key.",
            "The other sites open with your search filled in.",
            "Add a site: search it for one word and paste the address you get.",
        ]),
        Part(id: "results", title: "Results", symbol: "list.bullet.rectangle.portrait.fill", hex: Paint.blue, lines: [
            "\"Usually sold for\" is the middle price of sales on Tradera in the last 4 months.",
            "The line under it opens every sale.",
            "Add a find brings an ad from another site into the list.",
        ]),
        Part(id: "risk", title: "Risk", symbol: "shield.lefthalf.filled", hex: Paint.amber, lines: [
            "The price, the seller's ratings and how they want to be paid decide it.",
            "The reasons always stand beside it.",
            "It is an estimate: look at the ad yourself before you pay.",
        ]),
        Part(id: "paragon", title: "PARAGON", symbol: "folder.fill", hex: Paint.olive, lines: [
            "Choose a project for the item.",
            "Task sends the ad with its link to that project.",
            "PARAGON files it the next time you open it.",
        ]),
    ]
    public static let signs: [Sign] = [
        Sign(id: "low", symbol: "checkmark.shield.fill", hex: Paint.green, name: "Shield with a tick", meaning: "Low risk"),
        Sign(id: "some", symbol: "exclamationmark.shield.fill", hex: Paint.amber, name: "Shield with an exclamation mark", meaning: "Some risk: read the reasons"),
        Sign(id: "high", symbol: "xmark.shield.fill", hex: "FF3B30", name: "Red shield with a cross", meaning: "High risk"),
        Sign(id: "star", symbol: "star.fill", hex: Paint.pink, name: "Star", meaning: "The ad names one of your wishes"),
        Sign(id: "older", symbol: "calendar", hex: Paint.orange, name: "Calendar on an ad", meaning: "Its title names an older year than you want"),
        Sign(id: "out", symbol: "arrow.up.right.square", hex: Paint.slate, name: "Arrow out of a square", meaning: "Opens a web page"),
        Sign(id: "sent", symbol: "checkmark.circle.fill", hex: Paint.olive, name: "Tick in a circle", meaning: "A task was sent to PARAGON"),
    ]
}
