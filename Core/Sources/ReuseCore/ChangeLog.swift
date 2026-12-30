import Foundation

/// What's new: every version, newest first, in plain words.
public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String, date: String, new: [String], changed: [String], fixed: [String]
    public var id: String { version }
}
public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.2", date: "30 Dec 2026", new: [
            "Tap the risk of an ad: you see what raises it, what is not known, what speaks for it, and what to do now. A line shows where its price lies among the sales.",
            "The search starts by itself when you open an item. The old list stays until the new one is there.",
            "\"Lowest price first\" asks Tradera for its cheapest ads, and \"Ending soonest first\" for the auctions that end next. Before, only the 50 most fitting ads were sorted.",
            "When Tradera has nothing: \"Without price limits\" and \"Fewer words\" search again with one tap. Your item stays as it is.",
            "The buttons of other sites say when you last opened them.",
            "Tradera's key comes step by step, one thing on each page, and ends with \"It works\". A Connect button stands right at Tradera under Where to look.",
            "On the iPhone, a bar above the keys has Back, Next and Search.",
            "\"Usually sold for\" also says between which prices most were sold.",
            "One (i) on Results explains the usual price and the risk.",
            "An address that only pretends to be Blocket, Tradera, Marketplace or mResell is a reason for high risk. Only the address is read, never the page.",
            "An ad that says broken or locked says so as its reason, and comes last.",
            "The iPhone's first page says it when your iCloud is full, off or silent, and what to do.",
        ], changed: [
            "A price that was not compared is never green. Without a usual price, the price when new is used as a rough check.",
            "Small sums up to 500 kr, and things you pay for when you meet, are at most \"Some risk\". A false address stays red.",
            "The risk is a coloured sign in the corner of each ad, with its reasons in one line. Before, every ad had a wide band.",
            "Results is tighter: prices in one band, sites in one row, and at least two ads on the iPhone's first screen.",
            "The price against the usual one stands in a small blue label.",
            "Green, amber and red now belong to the risk alone, and purple to Tradera alone. Parts, fields and sites have new colours.",
            "Plainer names: My list, Looking for, New, Add an ad, See the ad, Tap to search there.",
            "The risk shows for the top ads first. The list stays still until all are in.",
            "A new item starts with the sites you used last. Before, always with the four standard ones.",
            "Each sale stands on one line: price, date, arrow.",
            "When the sales cannot be fetched, the usual price from before stays with its date, and \"Try again\" fetches only the sales.",
            "Without internet the search waits and starts by itself when it is back. When the key is refused, the button opens the key.",
            "From this version on, a device with an older version can go on saving when a newer one adds something, and nothing is lost.",
        ], fixed: [
            "\"New price 12 000 kr, now 6 000 kr\" was read as 12 000. The price when new and the freight are now skipped.",
            "A second pasted ad kept the name and price of the first.",
            "A seller with only bad ratings could get \"Some risk\". It is now high.",
            "An unknown address you typed was saved as Blocket.",
            "Settings said \"Connected\" before the key was checked.",
            "An auction that had ended could stay in the list.",
            "\"Lowest price first\" mixed bids with fixed prices. Fixed prices now come first.",
            "\"No ads on Tradera now\" was not said when you had added an ad yourself.",
            "A swipe could close a page and lose what you typed. A half-typed ad is there again, also after the app was closed.",
            "Save and Send were white. They are now in full colour.",
        ]),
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
