import UIKit
import SwiftUI
import UniformTypeIdentifiers

/// Share › Reuse: which item is this ad for? Save, and it waits there. The app opens no page and reads none.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: SharePage(read: { [weak self] in await self?.shared() ?? "" }, close: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) }))
        addChild(host); host.view.frame = view.bounds; host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view); host.didMove(toParent: self)
    }
    /// The words and the link that were shared, as one text.
    private func shared() async -> String {
        var parts: [String] = []
        for item in (extensionContext?.inputItems as? [NSExtensionItem]) ?? [] {
            for p in item.attachments ?? [] {
                if p.hasItemConformingToTypeIdentifier(UTType.url.identifier), let u = try? await p.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL, !u.isFileURL { parts.append(u.absoluteString) }
                else if p.hasItemConformingToTypeIdentifier(UTType.plainText.identifier), let t = try? await p.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String { parts.insert(t, at: 0) }
            }
            if let t = item.attributedContentText?.string ?? item.attributedTitle?.string, !t.isEmpty, !parts.contains(where: { $0.contains(t) }) { parts.insert(t, at: 0) }
        }
        return String(parts.joined(separator: "\n").prefix(20_000))
    }
}

private struct SharePage: View {
    var read: () async -> String
    var close: () -> Void
    @State private var text: String?
    @State private var items: [Shared.Item] = []
    @State private var chosen = ""
    @State private var failed = false
    /// The item list is open: Escape and Enter are its, not the page's.
    @State private var listOpen = false
    private let blue = Color(red: 0x25 / 255, green: 0x63 / 255, blue: 0xEB / 255)

    var body: some View {
        NavigationStack {
            Form {
                if let text {
                    if text.isEmpty { Text("There is no link in what you shared.") }
                    else {
                        Section { Text(text).font(.subheadline).lineLimit(4) } header: { Text("The ad").textCase(nil) }
                        Section {
                            if items.isEmpty { Text("It starts a new item in Reuse.").foregroundStyle(.secondary) }
                            if items.count > 12 {
                                // Many items: the list with a search on top.
                                SearchPickButton(title: "Item", items: items.map { PickItem(id: $0.id, name: $0.title) }, chosen: [chosen], tint: blue, key: "share-item", isOpen: $listOpen) { chosen = $0 }
                            }
                            ForEach(items.count > 12 ? [] : items) { i in
                                Button { chosen = i.id } label: {
                                    HStack(spacing: 10) { Image(systemName: chosen == i.id ? "largecircle.fill.circle" : "circle").foregroundStyle(chosen == i.id ? blue : .secondary); Text(i.title).foregroundStyle(.primary); Spacer(minLength: 0) }.contentShape(Rectangle())
                                }.accessibilityAddTraits(chosen == i.id ? .isSelected : [])
                            }
                        } header: { Text("For which item?").textCase(nil) } footer: { if failed { Text("It could not be saved. Copy the link and paste it in Reuse.").foregroundStyle(.red) } }
                    }
                } else { ProgressView() }
            }
            .navigationTitle("Add to Reuse").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel, action: close).disabled(listOpen) }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: { Text("Save").foregroundStyle(.white) }.buttonStyle(.borderedProminent).tint(blue).allowsHitTesting(text?.isEmpty == false).disabled(listOpen).accessibilityIdentifier("share-save")
                }
            }
        }
        .task { items = Shared.readItems(); chosen = items.first?.id ?? ""; text = await read() }
    }
    private func save() {
        guard let text, !text.isEmpty else { return }
        if Shared.add(.init(id: UUID().uuidString.lowercased(), thingID: chosen, text: text, at: Date())) { close() } else { failed = true }
    }
}
