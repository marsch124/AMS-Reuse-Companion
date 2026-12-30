import SwiftUI
import ReuseCore

/// "How it works": one group per part with a few one-sentence lines, then "Signs in this app". The words are in ReuseCore.
struct GuideView: View {
    var body: some View {
        Form {
            ForEach(Guide.parts) { part in
                Section {
                    ForEach(part.lines, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
                } header: { PartHeading(text: part.title, symbol: part.symbol, colour: Color(hex: part.hex)) }
                .accessibilityIdentifier("guide-part-\(part.id)")
            }
            Section {
                ForEach(Guide.signs) { sign in
                    HStack(spacing: 10) {
                        IconBadge(symbol: sign.symbol, colour: sign.id == "high" ? .red : Color(hex: sign.hex), size: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(sign.name)
                            Text(sign.meaning).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine).accessibilityIdentifier("guide-sign-\(sign.id)")
                }
            } header: { PartHeading(text: "Signs in this app", symbol: "signpost.right.fill", colour: Theme.item) }
        }
        .formStyle(.grouped).navigationTitle("How it works").inlineTitle().screenID("guide-screen")
    }
}

struct WhatsNewView: View {
    var body: some View {
        Form {
            ForEach(ChangeLog.entries) { e in
                Section {
                    group("New", e.new, Paint.green, "plus.circle.fill")
                    group("Changed", e.changed, Paint.blue, "arrow.left.arrow.right.circle.fill")
                    group("Fixed", e.fixed, Paint.orange, "bandage.fill")
                } header: { Text("Version \(e.version), \(e.date)").font(.headline).textCase(nil) }
            }
        }
        .formStyle(.grouped).navigationTitle("What's new").inlineTitle().screenID("whatsnew-screen")
    }
    @ViewBuilder private func group(_ title: String, _ items: [String], _ hex: String, _ symbol: String) -> some View {
        if !items.isEmpty {
            PartHeading(text: title, symbol: symbol, colour: Color(hex: hex))
            ForEach(items, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
