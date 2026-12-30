import Foundation
import Security

/// What passes between the Share page and the app: his items to choose from, and the ads he shared. It lies in the
/// app's own keychain group on this device. The Share page never reads a web page; it takes only what was shared.
enum Shared {
    struct Item: Codable, Equatable, Identifiable { var id: String; var title: String }
    struct Ad: Codable, Equatable, Identifiable { var id: String; var thingID: String; var text: String; var at: Date }

    private static let group = "D24ENP83QQ.com.schabbauer.AMSReuseCompanion"
    private static let ads = "com.schabbauer.AMSReuseCompanion.shared", items = "com.schabbauer.AMSReuseCompanion.items"
    private static func query(_ service: String, _ account: String?) -> [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccessGroup: group, kSecUseDataProtectionKeychain: true]
        if let account { q[kSecAttrAccount] = account }
        return q
    }
    private static func save(_ d: Data, _ service: String, _ account: String) -> Bool {
        let q = query(service, account)
        let s = SecItemUpdate(q as CFDictionary, [kSecValueData: d] as CFDictionary)
        if s == errSecSuccess { return true }
        guard s == errSecItemNotFound else { return false }
        var new = q; new[kSecValueData] = d; new[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    static func write(_ list: [Item]) { if let d = try? JSONEncoder().encode(Array(list.prefix(100)).map { Item(id: $0.id, title: String($0.title.prefix(80))) }) { _ = save(d, items, "list") } }
    static func readItems() -> [Item] {
        var q = query(items, "list"); q[kSecReturnData] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return [] }
        return (try? JSONDecoder().decode([Item].self, from: d)) ?? []
    }

    /// Each ad lies by itself, so one that is shared while the app takes the others is never lost.
    static func add(_ ad: Ad) -> Bool { (try? JSONEncoder().encode(ad)).map { save($0, ads, ad.id) } ?? false }
    static func waiting() -> [Ad] {
        var q = query(ads, nil); q[kSecReturnData] = true; q[kSecReturnAttributes] = true; q[kSecMatchLimit] = kSecMatchLimitAll
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let list = out as? [[CFString: Any]] else { return [] }
        return list.compactMap { ($0[kSecValueData] as? Data).flatMap { try? JSONDecoder().decode(Ad.self, from: $0) } }.sorted { $0.at < $1.at }
    }
    static func remove(_ id: String) { SecItemDelete(query(ads, id) as CFDictionary) }
}
