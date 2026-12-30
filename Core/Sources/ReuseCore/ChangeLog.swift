import Foundation

/// What's new: every version, newest first, in plain words.
public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String, date: String, new: [String], changed: [String], fixed: [String]
    public var id: String { version }
}
public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.1", date: "30 Dec 2026", new: [
            "The first version. AMS Reuse Companion helps you buy second-hand: one place to say what you want, and one list of what is for sale.",
            "Describe an item in your own words, with its model, a price from and to, a year, your wishes and its price when new. Everything you type is kept at once.",
            "\"Fill in the rest\" reads the model, year and wishes out of your description, on devices with Apple Intelligence. It fills only empty fields, and nothing leaves the device.",
            "Keep several items side by side and switch between them in the Items menu.",
            "Tradera is searched inside the app: ads with picture, price, seller and ratings. It needs a free key from Tradera, which you type in yourself; it is kept in your keychain.",
            "Blocket, Marketplace and mResell open in your browser with your search filled in. You can add sites of your own.",
            "\"Usually sold for\" is the middle price of what sold on Tradera in the last 4 months, or a shorter time for things that sell very often. New and broken ones are left out. It opens the list of those sales.",
            "Each ad shows how far it is under or over the usual price.",
            "Each ad has a risk: low, some or high, always with the reasons.",
            "\"Add a find\" keeps an ad from any site in the same list: copy its link and paste it.",
            "The list shows the lowest risk first, the lowest price first, or what ends soonest.",
            "PARAGON: choose one of your projects for an item, and send a task about an ad with its link. PARAGON files it the next time you open it.",
            "iPhone has tabs, iPad two columns, the Mac three columns with menus and keys.",
            "Your items are kept in iCloud and show on your iPhone, iPad and Mac. A safety copy is made every day you change something.",
            "Settings has How it works, with Signs in this app, and What's new.",
        ], changed: [], fixed: []),
    ]
    public static var newest: ChangeEntry { entries[0] }
}
