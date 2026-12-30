import Foundation

/// The paint box, the same in all of the owner's new apps. No teal; red means high risk or an alarm and nothing else.
public enum Paint {
    public static let blue = "2563EB", violet = "7C3AED", brown = "8B5E34", indigo = "4F46E5", green = "1F9D55", amber = "D97706", sky = "0EA5E9",
                      pink = "DB2777", magenta = "C026D3", olive = "64801A", slate = "5B6B7F", gold = "B7860B", grape = "6B21A8", orange = "EA6A0A"
    /// The colour of a site: the built-in ones have their own, his get one from their name.
    public static func site(_ id: String) -> String {
        switch id {
        case Site.tradera.id: violet
        case Site.blocket.id: blue
        case Site.marketplace.id: brown
        case Site.mresell.id: magenta
        default: spread(id)
        }
    }
    public static func symbol(site id: String) -> String {
        switch id {
        case Site.tradera.id: "hammer.fill"
        case Site.blocket.id: "storefront.fill"
        case Site.marketplace.id: "person.2.fill"
        case Site.mresell.id: "laptopcomputer"
        default: "globe"
        }
    }
    static func spread(_ text: String) -> String {
        let box = [sky, gold, grape, pink, indigo, orange]
        return box[text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % box.count]
    }
}
