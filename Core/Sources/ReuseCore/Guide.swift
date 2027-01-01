import Foundation

// "How it works" as data, so a test can check it (one short sentence per line, 2–5 lines a part). A line describes only
// what is on a screen in this version. It has words and signs; pictures follow (paused for every app until 31 Dec 2026).
public enum Guide {
    public static let appVersion = "0.4.3"
    public struct Sign: Sendable, Equatable, Identifiable { public let id, symbol, hex, name, meaning: String }
    public struct Part: Sendable, Equatable, Identifiable { public let id, title, symbol, hex: String; public let lines: [String] }

    public static let parts: [Part] = [
        Part(id: "item", title: "Looking for", symbol: "tag.fill", hex: Paint.navy, lines: [
            "Say what you want in one sentence, then tap Fill in the rest.",
            "Each search word is a tile: tap it to leave it out.",
            "More details has the model, year, wishes and price when new.",
            "My list shows every item, with a search past twelve; Check all searches them all.",
        ]),
        Part(id: "sites", title: "Where to look", symbol: "globe", hex: Paint.sky, lines: [
            "Tradera's ads show in the app once you have its free key: tap Connect.",
            "The other sites open with your search filled in.",
            "Add a site leads you through it step by step.",
        ]),
        Part(id: "results", title: "Results", symbol: "list.bullet.rectangle.portrait.fill", hex: Paint.blue, lines: [
            "Tap an ad for its pictures, its text, its cost and its risk.",
            "Keep puts it on top; More has the rest, also Not for me.",
            "Copy an ad's link on another site and tap Paste here.",
            "On iPhone and iPad it is shorter: Share, then Reuse.",
            "Tap \"Usually sold for\" to choose which sales count.",
        ]),
        Part(id: "risk", title: "Risk", symbol: "shield.lefthalf.filled", hex: Paint.amber, lines: [
            "The sign in an ad's corner says low, some or high; tap it to see why.",
            "An ad from another site first asks you a few things.",
            "A price that was not compared is never green.",
            "It is an estimate: look at the ad yourself before you pay.",
            "More has Before you pay; Settings has If it went wrong.",
        ]),
        Part(id: "sell", title: "Sell", symbol: "megaphone.fill", hex: Paint.plum, lines: [
            "Name it, take the photos in the tiles, and tap five answers.",
            "Three prices come from what like it sold for on Tradera.",
            "The ad stands ready in Swedish for each site; you copy it and put it up.",
            "Something you marked as bought can be sold with one tap.",
        ]),
        Part(id: "buyers", title: "Buyers and money", symbol: "person.2.wave.2.fill", hex: Paint.pink, lines: [
            "Switch on \"The ad is up\", then add everyone who writes.",
            "Reserve keeps it for one buyer; Reply has short Swedish answers.",
            "Hand it over only when the money is in your own Swish.",
            "After Sold it says what you got and which ads to take down.",
            "Proof keeps serial number, receipt and parcel with the sale.",
        ]),
        Part(id: "paragon", title: "PARAGON", symbol: "folder.fill", hex: Paint.khaki, lines: [
            "Choose a project for the item under More details; type to find it.",
            "Task sends the ad with its link to that project.",
            "PARAGON files it the next time you open it.",
        ]),
        Part(id: "back", title: "Putting back", symbol: "arrow.uturn.backward", hex: Paint.steel, lines: [
            "Undo stands at the foot right after you remove or hide something.",
            "Settings, Removed puts one thing back later.",
            "Safety copies put back a whole day.",
        ]),
    ]
    public static let signs: [Sign] = [
        Sign(id: "low", symbol: "checkmark.shield.fill", hex: Paint.green, name: "Shield with a tick", meaning: "Low risk"),
        Sign(id: "some", symbol: "exclamationmark.shield.fill", hex: Paint.amber, name: "Shield with an exclamation mark", meaning: "Some risk: something is unclear"),
        Sign(id: "high", symbol: "xmark.shield.fill", hex: "FF3B30", name: "Red shield with a cross", meaning: "High risk"),
        Sign(id: "asking", symbol: "questionmark.circle.fill", hex: Paint.slate, name: "Question mark", meaning: "Answers are missing, so there is no risk yet"),
        Sign(id: "kept", symbol: "pin.fill", hex: Paint.navy, name: "Pin", meaning: "You keep this ad; it stands on top"),
        Sign(id: "asked", symbol: "bubble.left.fill", hex: Paint.navy, name: "Speech bubble", meaning: "You asked the seller"),
        Sign(id: "agreed", symbol: "hands.clap.fill", hex: Paint.navy, name: "Hands", meaning: "You agreed with the seller"),
        Sign(id: "bought", symbol: "bag.fill", hex: Paint.navy, name: "Bag", meaning: "You bought it"),
        Sign(id: "gone", symbol: "flag.slash.fill", hex: Paint.navy, name: "Flag crossed out", meaning: "Gone, no longer for sale"),
        Sign(id: "away", symbol: "clock.arrow.circlepath", hex: Paint.navy, name: "Clock with an arrow", meaning: "The search does not find this ad any more"),
        Sign(id: "counts", symbol: "checkmark.square.fill", hex: Paint.blue, name: "Tick in a square", meaning: "Chosen: this site, sale or ad counts"),
        Sign(id: "now", symbol: "largecircle.fill.circle", hex: Paint.navy, name: "Filled circle in My list", meaning: "The item that is open now"),
        Sign(id: "swedish", symbol: "character.bubble.fill", hex: Paint.pink, name: "Letter in a bubble", meaning: "Offers the Swedish word"),
        Sign(id: "star", symbol: "star.fill", hex: Paint.pink, name: "Star", meaning: "The ad names one of your wishes"),
        Sign(id: "older", symbol: "calendar", hex: Paint.rose, name: "Calendar on an ad", meaning: "Its title names an older year than you want"),
        Sign(id: "range", symbol: "smallcircle.filled.circle", hex: Paint.blue, name: "Dot on a line", meaning: "This ad's price; most sales lie in the blue part"),
        Sign(id: "about", symbol: "info.circle", hex: Paint.blue, name: "i in a circle", meaning: "Explains the usual price and the risk"),
        Sign(id: "out", symbol: "arrow.up.right.square", hex: Paint.slate, name: "Arrow out of a square", meaning: "Opens a web page"),
        Sign(id: "selling", symbol: "megaphone.fill", hex: Paint.plum, name: "Megaphone", meaning: "Something you sell"),
        Sign(id: "reserved", symbol: "lock.fill", hex: Paint.plum, name: "Lock", meaning: "Reserved for this buyer"),
        Sign(id: "sold", symbol: "checkmark.seal.fill", hex: Paint.plum, name: "Seal with a tick", meaning: "Sold"),
        Sign(id: "guard", symbol: "hand.raised.fill", hex: Paint.plum, name: "Raised hand", meaning: "What to watch before you hand it over"),
        Sign(id: "readable", symbol: "eye.trianglebadge.exclamationmark.fill", hex: Paint.slate, name: "Eye with a warning", meaning: "Something private can be read on this photo"),
        Sign(id: "sent", symbol: "checkmark.circle.fill", hex: Paint.khaki, name: "Tick in a circle", meaning: "A task was sent to PARAGON"),
    ]
}
