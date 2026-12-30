import Foundation

// "How it works" as data, so a test can check it (one short sentence per line, 2–5 lines a part). A line describes only
// what is on a screen in this version. It has words and signs; pictures follow (paused for every app until 31 Dec 2026).
public enum Guide {
    public static let appVersion = "0.2"
    public struct Sign: Sendable, Equatable, Identifiable { public let id, symbol, hex, name, meaning: String }
    public struct Part: Sendable, Equatable, Identifiable { public let id, title, symbol, hex: String; public let lines: [String] }

    public static let parts: [Part] = [
        Part(id: "item", title: "Looking for", symbol: "tag.fill", hex: Paint.navy, lines: [
            "Say what you want; a model gives the best search.",
            "The line under the fields shows the words that are searched.",
            "My list holds everything you are looking for.",
            "New starts with the sites you used last.",
        ]),
        Part(id: "sites", title: "Where to look", symbol: "globe", hex: Paint.sky, lines: [
            "Tradera's ads show in the app once you have its free key: tap Connect.",
            "The other sites open with your search filled in.",
            "Add a site: search it for one word and paste the address you get.",
        ]),
        Part(id: "results", title: "Results", symbol: "list.bullet.rectangle.portrait.fill", hex: Paint.blue, lines: [
            "The search starts by itself when you open an item.",
            "Tap \"Usually sold for\" to see every sale.",
            "Add an ad brings one from another site into the list.",
            "Lowest price first asks Tradera for its cheapest ads.",
        ]),
        Part(id: "risk", title: "Risk", symbol: "shield.lefthalf.filled", hex: Paint.amber, lines: [
            "The sign in an ad's corner says low, some or high.",
            "Tap it to see why, and what to do now.",
            "A price that was not compared is never green.",
            "It is an estimate: look at the ad yourself before you pay.",
        ]),
        Part(id: "paragon", title: "PARAGON", symbol: "folder.fill", hex: Paint.khaki, lines: [
            "Choose a project for the item.",
            "Task sends the ad with its link to that project.",
            "PARAGON files it the next time you open it.",
        ]),
    ]
    public static let signs: [Sign] = [
        Sign(id: "low", symbol: "checkmark.shield.fill", hex: Paint.green, name: "Shield with a tick", meaning: "Low risk"),
        Sign(id: "some", symbol: "exclamationmark.shield.fill", hex: Paint.amber, name: "Shield with an exclamation mark", meaning: "Some risk: something is unclear"),
        Sign(id: "high", symbol: "xmark.shield.fill", hex: "FF3B30", name: "Red shield with a cross", meaning: "High risk"),
        Sign(id: "star", symbol: "star.fill", hex: Paint.pink, name: "Star", meaning: "The ad names one of your wishes"),
        Sign(id: "older", symbol: "calendar", hex: Paint.rose, name: "Calendar on an ad", meaning: "Its title names an older year than you want"),
        Sign(id: "range", symbol: "smallcircle.filled.circle", hex: Paint.blue, name: "Dot on a line", meaning: "This ad's price; most sales lie in the blue part"),
        Sign(id: "about", symbol: "info.circle", hex: Paint.blue, name: "i in a circle", meaning: "Explains the usual price and the risk"),
        Sign(id: "out", symbol: "arrow.up.right.square", hex: Paint.slate, name: "Arrow out of a square", meaning: "Opens a web page"),
        Sign(id: "sent", symbol: "checkmark.circle.fill", hex: Paint.khaki, name: "Tick in a circle", meaning: "A task was sent to PARAGON"),
    ]
}
