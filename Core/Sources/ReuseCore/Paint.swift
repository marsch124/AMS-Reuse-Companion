import Foundation

/// The paint box. No teal. Green, amber and red say how risky something is and nothing else (red also for alarms).
/// Purple is Tradera's alone, plum is selling. Every other part, field and site has a colour of its own.
public enum Paint {
    public static let green = "1F9D55", amber = "D97706", violet = "7C3AED"
    public static let blue = "2563EB", navy = "27408B", sky = "0284C7", steel = "4A6FA5", pink = "DB2777", rose = "9B4F6A",
                      brown = "8B5E34", khaki = "7B6B3A", slate = "5B6B7F", plum = "A21CAF"
    /// The colour of a site: the built-in ones have their own, his get one from their name.
    public static func site(_ id: String) -> String {
        switch id {
        case Site.tradera.id: violet
        case Site.blocket.id: brown
        case Site.marketplace.id: steel
        case Site.mresell.id: slate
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
        let box = [rose, pink, khaki, navy, sky]
        return box[text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % box.count]
    }
}
