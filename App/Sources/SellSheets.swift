import SwiftUI
import ReuseCore

/// Somebody who wants it.
struct BuyerSheet: View {
    var saleID: String
    var buyerID: String?
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var buyer = Buyer(saleID: "")
    @State private var start = Buyer(saleID: "")
    @State private var loaded = false
    @State private var ask = false
    @State private var problem: String?
    var body: some View {
        let sale = store.data.sale(saleID), sites = store.data.sellSites
        SavePage(title: buyerID == nil ? "Add a buyer" : "Buyer", id: "buyer", canSave: !buyer.name.trimmed.isEmpty || buyer.offer != nil, changed: loaded && buyer != start, action: save) {
            Section {
                Field(name: "Name", symbol: "person.fill", colour: Theme.sell) { TextField("Name", text: $buyer.name, prompt: Text("What they call themselves")).accessibilityIdentifier("buyer-name") }
                Field(name: "Offer", symbol: "banknote.fill", colour: Theme.results) { HStack { NumberField(name: "Offer", prompt: sale?.price.map { "You ask \(Money.text($0))" } ?? "None yet", value: $buyer.offer).accessibilityIdentifier("buyer-offer"); if buyer.offer != nil { Text("kr").foregroundStyle(.secondary) } } }
                Field(name: "Wrote on", symbol: buyer.site.isEmpty ? "globe" : Paint.symbol(site: buyer.site), colour: buyer.site.isEmpty ? Theme.services : Theme.site(buyer.site)) {
                    Picker("Wrote on", selection: $buyer.site) { Text("Not said").tag(""); ForEach(sites) { Text($0.name).tag($0.id) }; if !buyer.site.isEmpty, !sites.contains(where: { $0.id == buyer.site }) { Text("Another site").tag(buyer.site) } }.modifier(MenuInField()).accessibilityIdentifier("buyer-site")
                }
                Field(name: "Can come", symbol: "clock.fill", colour: Color(hex: Paint.brown)) {
                    if let at = buyer.comesAt {
                        HStack { DatePicker("Can come", selection: Binding(get: { at }, set: { buyer.comesAt = $0 })).datePickerStyle(.compact).labelsHidden().accessibilityIdentifier("buyer-when"); Spacer(minLength: 0); Button { buyer.comesAt = nil } label: { Text("Clear time") }.buttonStyle(SoftButton(colour: Theme.new)).fixedSize() }
                    } else { Button { buyer.comesAt = Self.nextHour } label: { Text("Set a time") }.buttonStyle(SoftButton(colour: Color(hex: Paint.brown))).accessibilityIdentifier("buyer-set-time") }
                }
                Field(name: "Note", symbol: "note.text", colour: Theme.new) { TextField("Note", text: $buyer.note, prompt: Text("For example: asks if it can be sent"), axis: .vertical).lineLimit(1...8).accessibilityIdentifier("buyer-note") }
            } footer: { if let problem { Text(problem) } }
            if buyerID != nil { Section { RemoveButton(text: "Remove this buyer") { ask = true }.accessibilityIdentifier("buyer-remove") } }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            var b = buyerID.flatMap { store.data.buyer($0) } ?? Buyer(saleID: saleID)
            // Most often the site where the ad is up.
            if buyerID == nil, let up = sale?.up, up.count == 1 { b.site = up[0] }
            buyer = b; start = b
        }
        .confirmationDialog("Remove \(buyer.title)?", isPresented: $ask, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if store.removeBuyer(buyer.id) { dismiss() } }
            Button("Cancel", role: .cancel) {}
        }
    }
    /// The next full hour.
    private static var nextHour: Date { Calendar.current.nextDate(after: Date(), matching: DateComponents(minute: 0), matchingPolicy: .nextTime) ?? Date() }
    /// Only what he changed here is written: what another device said meanwhile stays.
    private func save() -> Bool {
        guard store.data.sale(saleID) != nil else { problem = "This sale was removed on another device."; return false }
        guard buyerID != nil else { return store.saveBuyer(buyer) }
        guard var now = store.data.buyer(buyer.id) else { problem = "This buyer was removed on another device."; return false }
        if buyer.name != start.name { now.name = buyer.name.trimmed }
        if buyer.offer != start.offer { now.offer = buyer.offer }
        if buyer.site != start.site { now.site = buyer.site }
        if buyer.comesAt != start.comesAt { now.comesAt = buyer.comesAt }
        if buyer.note != start.note { now.note = buyer.note.trimmed }
        return store.saveBuyer(now)
    }
}

/// A short Swedish answer. He copies it and sends it himself.
struct ReplySheet: View {
    var saleID: String
    var buyerID: String?
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var kind = Reply.here
    @State private var text = ""
    @State private var copied = false
    @State private var loaded = false
    var body: some View {
        let sale = store.data.sale(saleID), buyer = buyerID.flatMap { store.data.buyer($0) }
        NavigationStack {
            Form {
                Section { Chips(all: Reply.allCases.map { ($0.rawValue, $0.title) }, on: [kind.rawValue], colour: Theme.sell, name: "reply") { kind = Reply(rawValue: $0) ?? .here }.tightRow() } header: { if let buyer { Text("To \(buyer.title)").textCase(nil) } }
                Section { TextField("Message", text: $text, axis: .vertical).lineLimit(3...20).textFieldStyle(.plain).labelsHidden().tightRow().accessibilityIdentifier("reply-text") } footer: { Text("In Swedish. Change what you like.") }
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Button { Clip.copy(text); withAnimation { copied = true } } label: { Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc").foregroundStyle(.white).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 3) }.mainButton(Theme.sell).buttonBorderShape(.capsule).accessibilityIdentifier("reply-copy")
                        if copied {
                            Flow(spacing: 8) {
                                if let site = store.data.site(buyer?.site ?? ""), let u = site.home { Link(destination: u) { Label("Open \(site.name)", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.site(site.id))) }
                                if let buyer, sale?.soldAt == nil {
                                    if kind == .no, buyer.answered != .no { Button { store.answer(buyer.id, .no) } label: { Text("Mark as no") }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("reply-mark-no") }
                                    if kind == .agreed, store.data.reserved(saleID)?.id != buyer.id { Button { store.answer(buyer.id, .reserved) } label: { Label("Reserve for \(buyer.title)", systemImage: "lock.fill") }.buttonStyle(SoftButton(colour: Theme.sell)).accessibilityIdentifier("reply-reserve") }
                                }
                            }
                        }
                    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            .formStyle(.grouped).tightPage().navigationTitle("Reply").inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("reply-done") } }
        }
        .macSheet().screenID("reply-sheet")
        .onAppear {
            guard !loaded, let sale else { return }
            loaded = true
            kind = Reply.fitting(store.data.stage(sale), buyer: buyer, isReserved: buyer != nil && store.data.reserved(saleID)?.id == buyer?.id); write()
        }
        .onChange(of: kind) { write() }
        .onChange(of: text) { copied = false }
    }
    private func write() { if let s = store.data.sale(saleID) { text = kind.text(s, buyer: buyerID.flatMap { store.data.buyer($0) }) } }
}

/// For how much, to whom, and where.
struct SoldForSheet: View {
    var saleID: String
    @EnvironmentObject private var store: Store
    @State private var price: Int?
    @State private var to = ""
    @State private var site = ""
    /// Its fee where the app does not know it, and whether it went by post.
    @State private var fee: Int?
    @State private var sent = false
    @State private var start: (Int?, String, String) = (nil, "", "")
    @State private var startMore: (Int?, Bool) = (nil, false)
    @State private var loaded = false
    @State private var gone = false
    var body: some View {
        let buyers = store.data.buyers(of: saleID), sale = store.data.sale(saleID)
        let net: Net? = sale.flatMap { s in guard price != nil else { return nil }; var x = s; x.sell(for: price, on: site, to: to, fee: fee, sent: sent); return x.got }
        SavePage(title: "Sold", id: "soldfor", canSave: price != nil, changed: loaded && (price != start.0 || to != start.1 || site != start.2 || fee != startMore.0 || sent != startMore.1), action: { gone = store.data.sale(saleID) == nil; return store.saveSale(saleID) { $0.sell(for: price, on: site, to: to, fee: fee, sent: sent); if !site.isEmpty, site != Site.tradera.id { $0.fees[site] = fee }; if $0.sends, $0.pickup { $0.sentAt = sent ? $0.sentAt ?? .stamp : nil } } }) {
            Section {
                Field(name: "Sold for", symbol: "banknote.fill", colour: Theme.results) { HStack { NumberField(name: "Sold for", prompt: "How much?", value: $price).accessibilityIdentifier("soldfor-price"); Text("kr").foregroundStyle(.secondary) } }
                Field(name: "Where", symbol: site.isEmpty ? "globe" : Paint.symbol(site: site), colour: site.isEmpty ? Theme.services : Theme.site(site)) {
                    Picker("Where", selection: Binding(get: { site }, set: { place($0) })) { Text("Somewhere else").tag(""); ForEach(store.data.sellSites) { Text($0.name).tag($0.id) }; if !site.isEmpty, !store.data.sellSites.contains(where: { $0.id == site }) { Text("Another site").tag(site) } }.modifier(MenuInField()).accessibilityIdentifier("soldfor-site")
                }
                if !site.isEmpty, site != Site.tradera.id {
                    Field(name: "What the site took", symbol: "percent", colour: Color(hex: Paint.steel)) {
                        HStack(spacing: 8) {
                            if fee == 0 { Text("Nothing"); Button { fee = nil } label: { Text("Change") }.buttonStyle(SoftButton(colour: Theme.new)) }
                            else { NumberField(name: "What the site took", prompt: "Not known", value: $fee).accessibilityIdentifier("soldfor-fee"); if fee != nil { Text("kr").foregroundStyle(.secondary) } else { Button { fee = 0 } label: { Text("Nothing") }.buttonStyle(SoftButton(colour: Color(hex: Paint.steel))).accessibilityIdentifier("soldfor-nofee") } }
                        }
                    }
                }
                if sale?.sends == true, sale?.pickup == true { Field(name: "The buyer got it", symbol: "figure.walk", colour: Color(hex: Paint.brown)) { Chips(all: [("no", "Picked up"), ("yes", "Sent")], on: [sent ? "yes" : "no"], colour: Color(hex: Paint.brown), name: "got") { sent = $0 == "yes" } } }
                if !buyers.isEmpty {
                    Field(name: "To", symbol: "person.fill", colour: Theme.sell) {
                        Picker("To", selection: $to) { Text("Not said").tag(""); ForEach(buyers) { Text($0.title).tag($0.id) }; if !to.isEmpty, !buyers.contains(where: { $0.id == to }) { Text("Somebody removed").tag(to) } }.modifier(MenuInField()).accessibilityIdentifier("soldfor-to")
                    }
                }
            } footer: { if gone { Text("This sale was removed on another device.") } else if let net, net.fee != nil || net.freight > 0 { Text(net.line + (net.fee == nil ? "." : ". You get \(Money.text(net.left)).")).accessibilityIdentifier("soldfor-net") } }
        }
        .onAppear {
            guard !loaded, let sale else { return }
            loaded = true
            let r = store.data.reserved(saleID)
            if sale.soldAt != nil { price = sale.sold; to = sale.soldTo; site = sale.soldSite } else { price = r?.offer ?? sale.price; to = r?.id ?? ""; site = r?.site ?? (sale.up.count == 1 ? sale.up[0] : "") }
            fee = sale.soldAt != nil ? sale.soldFee : sale.fees[site]
            sent = sale.soldAt != nil ? (sale.soldFreight ?? 0) > 0 || sale.sentAt != nil || (sale.sends && !sale.pickup) : sale.sends && (!sale.pickup || sale.sentAt != nil)
            start = (price, to, site); startMore = (fee, sent)
        }
        .onChange(of: to) { old, new in
            // Another buyer: their offer and site, as long as he typed nothing himself.
            guard loaded, old != new, price == start.0, site == start.2, let b = store.data.buyer(new), sale?.soldAt == nil else { return }
            if let o = b.offer { price = o }; if !b.site.isEmpty { place(b.site) }
            start.0 = price; start.2 = site
        }
    }
    /// Another site brings its own fee.
    private func place(_ to: String) { if site != to { site = to; fee = store.data.sale(saleID)?.fees[to] } }
}
