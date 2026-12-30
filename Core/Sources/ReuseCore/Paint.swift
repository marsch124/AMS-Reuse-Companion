import Foundation

/// The paint box, the same in all of the owner's new apps. No teal. Green, amber and red say how risky something is
/// and nothing else (red also for removing and alarms); every other part, field and site has a colour of its own.
public enum Paint {
    public static let blue = "2563EB", violet = "7C3AED", brown = "8B5E34", indigo = "4F46E5", green = "1F9D55", amber = "D97706", sky = "0284C7",
                      pink = "DB2777", magenta = "C026D3", olive = "64801A", slate = "5B6B7F", gold = "B7860B", grape = "6B21A8", orange = "EA6A0A"
    /// The colour of a site: the built-in ones have their own, his get one from their name.
    public static func site(_ id: String) -> String {
        switch id {
        case Site.tradera.id: violet
        case Site.blocket.id: gold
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
        let box = [slate, pink, grape, orange, indigo, sky]
        return box[text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % box.count]
    }
}
