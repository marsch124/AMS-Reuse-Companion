import SwiftUI
import ReuseCore

// Sell: the list of what he sells, and one page for each.

/// Buy or Sell, on the Mac and the iPad: at the top of the first column, on both sides. The iPhone has a tab.
struct SideSwitch: View {
    @EnvironmentObject private var desk: Desk
    var body: some View {
        Picker("Buy or sell", selection: Binding(get: { desk.tab == .sell }, set: { desk.tab = $0 ? .sell : .item })) { Text("Buy").tag(false); Text("Sell").tag(true) }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 12).padding(.vertical, 6).accessibilityIdentifier("side-switch")
    }
}

extension SaleStage {
    var symbol: String { switch self { case .draft: "pencil"; case .forSale: "megaphone.fill"; case .reserved: "lock.fill"; case .sold: "checkmark.seal.fill" } }
    func text(_ reserved: Buyer?) -> String { switch self { case .draft: "Not for sale yet"; case .forSale: "For sale"; case .reserved: "Reserved for \(reserved?.title ?? "a buyer")"; case .sold: "Sold" } }
}

/// One tap answers; the chosen ones are in full colour.
struct Chips: View {
    var all: [(id: String, title: String)]
    var on: Set<String>
    var colour: Color
    var name: String
    var tap: (String) -> Void
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Flow(spacing: 6) {
            ForEach(all, id: \.id) { a in
                let is_ = on.contains(a.id)
                Button { tap(a.id) } label: {
                    Text(a.title).font(.subheadline.weight(.medium)).lineLimit(1).foregroundStyle(is_ ? .white : Theme.ink(colour, scheme))
                        .padding(.horizontal, 10).padding(.vertical, 5).background(is_ ? AnyShapeStyle(colour) : AnyShapeStyle(Theme.wash(colour, scheme)), in: Capsule()).contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityLabel("\(name): \(a.title)").accessibilityAddTraits(is_ ? .isSelected : []).accessibilityIdentifier("\(name)-\(a.id)")
            }
        }.padding(.vertical, 2)
    }
}

/// Everything he sells or sold, and what he bought and could sell.
struct SellList: View {
    /// Next to the page (Mac, iPad): the open one is marked.
    var beside = false
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    var body: some View {
        let all = store.data.liveSales, now = all.filter { $0.soldAt == nil }, sold = all.filter { $0.soldAt != nil }, bought = store.data.boughtToSell
        Form {
            StorageNotices()
            Section {
                Button { desk.newSale(store) } label: { Label("Sell something", systemImage: "plus").foregroundStyle(.white).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 5) }
                    .mainButton(Theme.sell).buttonBorderShape(.capsule).controlSize(.large).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).accessibilityIdentifier("sell-new")
            }
            if all.isEmpty, bought.isEmpty { Section { Text("What you sell shows here: photos, price, the ad in Swedish, and who wants it.").font(.subheadline).foregroundStyle(.secondary).tightRow().accessibilityIdentifier("sell-empty") } }
            if !now.isEmpty { Section { ForEach(now) { row($0) } } header: { PartHeading(text: "Selling", symbol: "megaphone.fill", colour: Theme.sell) } }
            if !bought.isEmpty {
                Section {
                    ForEach(bought) { m in
                        HStack(spacing: 10) {
                            IconBadge(symbol: "bag.fill", colour: Theme.item, size: 34)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(m.title.trimmed.isEmpty ? "Something you bought" : m.title).lineLimit(2)
                                Text([(m.agreed ?? m.price).map { Money.text($0) }, m.standAt?.formatted(.dateTime.day().month(.abbreviated))].compactMap { $0 }.joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Button { desk.sell(m, store) } label: { Text("Sell it") }.buttonStyle(SoftButton(colour: Theme.sell)).fixedSize().accessibilityLabel("Sell \(m.title)").accessibilityIdentifier("sell-bought-\(m.id)")
                        }.tightRow().listRowBackground(Theme.card)
                    }
                } header: { PartHeading(text: "You bought these", symbol: "bag.fill", colour: Theme.item) }
            }
            if !sold.isEmpty { Section { ForEach(sold) { row($0) } } header: { PartHeading(text: "Sold", symbol: "checkmark.seal.fill", colour: Theme.sell) } }
        }
        .formStyle(.grouped).scrollContentBackground(.hidden).background(Theme.page).contentMargins(.top, 8, for: .scrollContent)
        #if os(iOS)
        .listSectionSpacing(12)
        #endif
        .navigationTitle("Sell").inlineTitle().screenID("sell-list")
    }
    private func row(_ s: Sale) -> some View {
        let stage = store.data.stage(s), buyers = store.data.buyers(of: s.id).filter { $0.answered != .no }.count, open = beside && desk.saleID == s.id
        let price = s.soldAt != nil ? s.sold : stage == .reserved ? store.data.reserved(s.id)?.offer ?? s.price : s.price
        return Button { desk.openSale(s.id) } label: {
            HStack(spacing: 10) {
                SaleImage(sale: s, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(s.name).lineLimit(2)
                    Text([stage.text(store.data.reserved(s.id)), price.map { Money.text($0) } ?? "", stage != .sold && buyers > 0 ? count(buyers, "buyer") : ""].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                if !beside { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).tightRow().listRowBackground(open ? Theme.sell.opacity(0.18) : Theme.card)
        .accessibilityElement(children: .combine).accessibilityAddTraits(open ? .isSelected : []).accessibilityIdentifier("sale-row-\(s.id)")
    }
}

/// Its first photo, else the sign of its kind.
struct SaleImage: View {
    var sale: Sale
    var size: CGFloat
    @EnvironmentObject private var store: Store
    var body: some View {
        if let p = store.data.photos(of: sale.id).first(where: { !$0.kind.isProof }) { PhotoView(photo: p, pixels: 200).frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)) }
        else { IconBadge(symbol: sale.kinds.symbol, colour: Theme.sell, size: size) }
    }
}

/// One thing he sells. Two columns where there is room, else one below the other.
struct SalePage: View {
    var saleID: String
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @EnvironmentObject private var photos: PhotoBox
    @Environment(\.colorScheme) private var scheme
    @State private var askRemove = false
    @State private var typingFee: String?
    /// The order of the parts as it was when he came: nothing jumps away under his finger when an ad goes up.
    @State private var wasUp = false

    private func text(_ path: WritableKeyPath<Sale, String>) -> Binding<String> {
        Binding(get: { desk.sale(saleID, store)?[keyPath: path] ?? "" }, set: { v in desk.editSale(saleID, store) { $0[keyPath: path] = v } })
    }
    private func number(_ path: WritableKeyPath<Sale, Int?>) -> Binding<Int?> {
        Binding(get: { desk.sale(saleID, store)?[keyPath: path] }, set: { v in desk.editSale(saleID, store) { $0[keyPath: path] = v } })
    }
    private func edit(_ body: (inout Sale) -> Void) { desk.editSale(saleID, store, body) }

    var body: some View {
        if let sale = desk.sale(saleID, store) {
            GeometryReader { g in
                if g.size.width >= 740 {
                    HStack(spacing: 0) {
                        form { what(sale); PhotosPart(sale: sale); answers(sale); price(sale); sites(sale) }
                        form { right(sale); remove(sale) }
                    }
                } else {
                    form {
                        if sale.soldAt != nil { sold(sale); proof(sale); buyers(sale); what(sale); PhotosPart(sale: sale); remove(sale) }
                        else if wasUp { buyers(sale); AdPart(sale: sale); price(sale); sites(sale); PhotosPart(sale: sale); what(sale); answers(sale); proof(sale); remove(sale) }
                        else { what(sale); PhotosPart(sale: sale); answers(sale); price(sale); sites(sale); AdPart(sale: sale); buyers(sale); proof(sale); remove(sale) }
                    }
                }
            }
            .background(Theme.page)
            .navigationTitle(sale.name).inlineTitle()
            .onAppear { wasUp = !sale.up.isEmpty }
            .task(id: "\(Search.words(sale.asThing))|\(market.ready)|\(market.hasKey)") {
                guard sale.soldAt == nil, (try? await Task.sleep(for: .milliseconds(store.isTestRun ? 50 : 1200))) != nil, let s = desk.sale(saleID, store) else { return }
                market.prices(s.asThing)
            }
            #if os(iOS)
            .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }.accessibilityIdentifier("sale-keys-done") } }
            #endif
            .confirmationDialog("Remove “\(sale.name)”?", isPresented: $askRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { desk.removeSale(saleID, store, market) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Its photos and buyers go away with it, on all your devices. Settings can put them back.") }
            .alert(photos.problem == .notKept ? "The photo could not be kept" : "This file is not a photo", isPresented: Binding(get: { photos.problem != nil && desk.sheet == nil }, set: { if !$0 { photos.problem = nil } })) { Button("OK", role: .cancel) {} } message: { Text(photos.problem == .notKept ? "This \(Device.word) may be full. Nothing was added." : "Choose another one.") }
            .screenID("sale-page")
        } else {
            ContentUnavailableView("Not here any more", systemImage: "megaphone", description: Text("It was removed. Settings, Removed can put it back.")).background(Theme.page)
        }
    }
    private func form(@ViewBuilder _ content: () -> some View) -> some View {
        Form { content() }.formStyle(.grouped).scrollContentBackground(.hidden).background(Theme.page).contentMargins(.top, 8, for: .scrollContent)
            #if os(iOS)
            .listSectionSpacing(12).scrollDismissesKeyboard(.interactively)
            #endif
    }
    @ViewBuilder private func right(_ s: Sale) -> some View {
        if s.soldAt != nil { sold(s); proof(s); buyers(s) } else { buyers(s); AdPart(sale: s); proof(s) }
    }

    // MARK: The parts

    private func what(_ s: Sale) -> some View {
        Section {
            Group {
                Field(name: "What you sell", symbol: "text.quote", colour: Theme.sell) { TextField("What you sell", text: text(\.title), prompt: Text("For example road bike, size 56"), axis: .vertical).lineLimit(1...4).accessibilityIdentifier("sale-title") }
                Field(name: "Maker and model", symbol: "barcode", colour: Theme.services) { TextField("Maker and model", text: text(\.model), prompt: Text("If you know it")).accessibilityIdentifier("sale-model") }
                Field(name: "Kind", symbol: s.kinds.symbol, colour: Theme.item) {
                    Picker("Kind", selection: Binding(get: { s.kinds }, set: { k in edit { $0.kind = k.rawValue } })) { ForEach(SaleKind.allCases) { Text($0.title).tag($0) } }.modifier(MenuInField()).accessibilityIdentifier("sale-kind")
                }
                if s.paid != nil || s.boughtAt != nil {
                    Label([s.paid.map { "You paid \(Money.text($0))" } ?? "You bought it", s.boughtAt?.formatted(.dateTime.day().month(.abbreviated).year())].compactMap { $0 }.joined(separator: ", "), systemImage: "bag.fill").font(.subheadline).foregroundStyle(Theme.ink(Theme.item, scheme)).tightRow().accessibilityIdentifier("sale-paid")
                }
            }.listRowBackground(Theme.card)
        }
    }

    private func answers(_ s: Sale) -> some View {
        Section {
            Group {
                Field(name: "Condition", symbol: "sparkles", colour: Theme.item) { Chips(all: Condition.answers.map { ($0.rawValue, $0.title) }, on: [s.condition], colour: Theme.item, name: "condition") { v in edit { $0.condition = $0.condition == v ? "" : v } } }
                Field(name: "Does it work?", symbol: "power", colour: Theme.results) { Chips(all: Works.answers.map { ($0.rawValue, $0.title) }, on: [s.works], colour: Theme.results, name: "works") { v in edit { $0.works = $0.works == v ? "" : v } } }
                Field(name: "Faults", symbol: "bandage.fill", colour: Color(hex: Paint.rose)) {
                    Chips(all: Phrase.faults.map { ($0.id, $0.title) }, on: Set(s.faults), colour: Color(hex: Paint.rose), name: "faults") { v in edit { $0.faults = Sale.toggled($0.faults, v, none: "none") } }
                    TextField("Faults", text: text(\.faultWords), prompt: Text("Or in your own words"), axis: .vertical).lineLimit(1...4).accessibilityIdentifier("sale-faults")
                }
                Field(name: "What comes with it", symbol: "shippingbox.fill", colour: Theme.new) {
                    Chips(all: Phrase.comes.map { ($0.id, $0.title) }, on: Set(s.comes), colour: Theme.new, name: "comes") { v in edit { $0.comes = Sale.toggled($0.comes, v, none: "nothing") } }
                    TextField("What comes with it", text: text(\.comesWords), prompt: Text("Or in your own words"), axis: .vertical).lineLimit(1...4).accessibilityIdentifier("sale-comes")
                }
                Field(name: "How the buyer gets it", symbol: "figure.walk", colour: Color(hex: Paint.brown)) {
                    Chips(all: [("pickup", "Picks it up"), ("sends", "I send it")], on: Set((s.pickup ? ["pickup"] : []) + (s.sends ? ["sends"] : [])), colour: Color(hex: Paint.brown), name: "how") { v in edit { if v == "pickup" { $0.pickup.toggle() } else { $0.sends.toggle() } } }
                    if s.pickup { TextField("Town", text: text(\.place), prompt: Text("Town, no street")).accessibilityIdentifier("sale-place") }
                    if s.sends { HStack(spacing: 6) { Text("Freight you pay"); NumberField(name: "Freight you pay", prompt: "None", value: number(\.freight)).accessibilityIdentifier("sale-freight"); if s.freight != nil { Text("kr").foregroundStyle(.secondary) } } }
                }
            }.listRowBackground(Theme.card)
        } header: { PartHeading(text: "Five questions", symbol: "questionmark.bubble.fill", colour: Theme.item) }
    }

    private func price(_ s: Sale) -> some View {
        let thing = s.asThing, words = Search.words(thing), found = market.hasKey ? market.found[s.id].flatMap { $0.askedWords == words ? $0 : nil } : nil, usual = found?.usual(for: thing), three = ThreePrices(usual)
        return Section {
            Group {
                if let three {
                    HStack(spacing: 8) {
                        ForEach(three.all, id: \.name) { t in
                            let on = s.price == t.price
                            Button { edit { $0.price = t.price } } label: {
                                VStack(spacing: 0) { Text(t.name).font(.subheadline.weight(.medium)); Text(Money.text(t.price)).font(.headline).monospacedDigit().minimumScaleFactor(0.7) }.lineLimit(1)
                                    .foregroundStyle(on ? .white : Theme.ink(Theme.results, scheme)).padding(.vertical, 6).padding(.horizontal, 4).frame(maxWidth: .infinity)
                                    .background(on ? AnyShapeStyle(Theme.results) : AnyShapeStyle(Theme.wash(Theme.results, scheme)), in: RoundedRectangle(cornerRadius: 10, style: .continuous)).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("price-\(t.name)")
                        }
                    }.tightRow()
                }
                if found != nil, found?.soldMissing != true, !words.isEmpty {
                    Button { desk.sheet = .saleSold(s.id) } label: {
                        HStack { Text(three.map { "From \($0.sales) sold on Tradera in \(found?.period ?? "4 months")" } ?? (found!.sold.isEmpty && market.readingSold.contains(s.id) ? "Reading what like it sold for" : "Too few like it sold to suggest a price")).font(.subheadline); Spacer(minLength: 4); if market.readingSold.contains(s.id) { ProgressView().controlSize(.small) } else { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) } }.contentShape(Rectangle())
                    }.buttonStyle(.plain).tightRow().accessibilityIdentifier("price-from")
                    if three != nil, ![.open, .yes, .none].contains(s.worksHow) { Text("These are prices for ones that work.").font(.subheadline).foregroundStyle(.secondary).tightRow() }
                } else if !market.hasKey {
                    Button { desk.sheet = .key } label: { Label("Connect Tradera to see what like it sold for", systemImage: "hammer.fill").font(.subheadline) }.buttonStyle(.borderless).foregroundStyle(Theme.ink(Theme.site(Site.tradera.id), scheme)).tightRow().accessibilityIdentifier("price-connect")
                } else if market.readingSold.contains(s.id) {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Reading what like it sold for").font(.subheadline).foregroundStyle(.secondary) }.tightRow()
                } else if market.keyRefused {
                    Spread { Text("Tradera does not take your key.").font(.subheadline).foregroundStyle(.secondary) } second: { Button { desk.sheet = .key } label: { Label("Check the key", systemImage: "key.fill") }.buttonStyle(SoftButton(colour: Theme.site(Site.tradera.id))).accessibilityIdentifier("price-key") }.tightRow()
                } else if found?.soldMissing == true {
                    Spread { Text("Tradera did not send its sales.").font(.subheadline).foregroundStyle(.secondary) } second: { Button { market.prices(thing, again: true) } label: { Label("Try again", systemImage: "arrow.clockwise") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("price-again") }.tightRow()
                } else if !words.isEmpty {
                    Spread { Text("Not read for these words yet.").font(.subheadline).foregroundStyle(.secondary) } second: { Button { market.prices(thing, again: true) } label: { Label("Read now", systemImage: "arrow.clockwise") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("price-read") }.tightRow()
                }
                if market.hasKey, !words.isEmpty {
                    Field(name: "Searched for", symbol: "magnifyingglass", colour: Theme.services) {
                        TextField("Searched for", text: Binding(get: { words }, set: { v in let plain = Search.plainWords(thing); edit { $0.words = v.trimmed == plain ? "" : v; $0.wordsFor = v.trimmed == plain ? "" : plain } })).accessibilityIdentifier("sale-words")
                    }
                }
                Field(name: "Your price", symbol: "banknote.fill", colour: Theme.results) { kr("Your price", \.price, "How much?", "sale-price") }
                Field(name: "Lowest you take, only you see it", symbol: "arrow.down.to.line", colour: Theme.new) { kr("Lowest you take", \.lowest, "Not decided", "sale-lowest") }
            }.listRowBackground(Theme.card)
        } header: { PartHeading(text: "Price", symbol: "banknote.fill", colour: Theme.results) }
    }
    private func kr(_ name: String, _ path: WritableKeyPath<Sale, Int?>, _ prompt: String, _ id: String) -> some View {
        HStack { NumberField(name: name, prompt: prompt, value: number(path)).id("\(id)-\(saleID)").accessibilityIdentifier(id); Text("kr").foregroundStyle(.secondary) }
    }

    private func sites(_ s: Sale) -> some View {
        let thing = s.asThing, found = market.found[s.id], sales = market.hasKey && found?.askedWords == Search.words(thing) ? found?.usual(for: thing)?.sales ?? 0 : 0
        return Section {
            ForEach(store.data.sellSites) { site in siteRow(s, site) }.listRowBackground(Theme.card)
        } header: { PartHeading(text: "Where you sell it", symbol: "globe", colour: Color(hex: Paint.steel)) }
        footer: { if let a = WhereToSell.advice(s, sales: sales) { Text(a).accessibilityIdentifier("sale-advice") } }
    }
    private func siteRow(_ s: Sale, _ site: Site) -> some View {
        let on = s.sites.contains(site.id), net = Net.of(s, on: site.id)
        return HStack(alignment: .center, spacing: 10) {
            Button { edit { x in if on { x.sites.removeAll { $0 == site.id } } else { x.sites.append(site.id) } } } label: {
                HStack(spacing: 10) { Image(systemName: on ? "checkmark.square.fill" : "square").font(.title3).foregroundStyle(on ? AnyShapeStyle(Theme.results) : AnyShapeStyle(.secondary)); IconBadge(symbol: Paint.symbol(site: site.id), colour: Theme.site(site.id), size: 34) }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(site.name).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("sell-site-\(site.id)")
            VStack(alignment: .leading, spacing: 0) {
                Spread { Text(site.name) } second: { if let net { Text(net.fee == nil ? "\(Money.text(net.left)) before its fee" : "You get \(Money.text(net.left))").font(.subheadline.weight(.semibold)).accessibilityIdentifier("net-\(site.id)") } }
                if site.id == Site.tradera.id { Text(net?.line ?? "Fee 10%, at most 200 kr").font(.subheadline).foregroundStyle(.secondary) }
                else if typingFee == site.id { HStack(spacing: 6) { Text("Fee").font(.subheadline); NumberField(name: "Fee on \(site.name)", prompt: "How much?", value: Binding(get: { s.fees[site.id] }, set: { v in edit { $0.fees[site.id] = v } })).accessibilityIdentifier("fee-\(site.id)"); Text("kr").foregroundStyle(.secondary) } }
                else {
                    Menu {
                        Button("No fee") { edit { $0.fees[site.id] = 0 } }
                        Button("Type the fee…") { typingFee = site.id }
                        if s.fees[site.id] != nil { Button("Not known") { edit { $0.fees[site.id] = nil } } }
                    } label: { HStack(spacing: 4) { Text(s.fees[site.id].map { $0 == 0 ? "No fee" : "Fee \(Money.text($0))" } ?? "Fee not known"); Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }.font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.steel), scheme)) }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().accessibilityIdentifier("fee-menu-\(site.id)")
                }
            }
        }.tightRow()
    }

    private func buyers(_ s: Sale) -> some View {
        let stage = store.data.stage(s), reserved = store.data.reserved(s.id), list = store.data.buyers(of: s.id), kept = store.data.sale(s.id) != nil
        return Group {
            if kept, stage != .draft || !list.isEmpty {
                Section {
                    Group {
                        ForEach(list) { b in BuyerRow(sale: s, buyer: b, isReserved: b.id == reserved?.id, isSold: stage == .sold) }
                        if stage != .sold {
                            if let line = SellerGuard.line(s, stage: stage, reserved: reserved) { Label { Text(line).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "hand.raised.fill").foregroundStyle(Theme.ink(Theme.sell, scheme)) }.font(.subheadline.weight(.medium)).tightRow().accessibilityElement(children: .ignore).accessibilityLabel(line).accessibilityIdentifier("sale-guard") }
                            Flow(spacing: 8) {
                                Button { desk.sheet = .buyer(s.id, nil) } label: { Label("Add a buyer", systemImage: "plus") }.buttonStyle(SoftButton(colour: Theme.sell)).accessibilityIdentifier("buyer-add")
                                if list.isEmpty { Button { desk.sheet = .reply(s.id, nil) } label: { Label("Replies", systemImage: "envelope") }.buttonStyle(SoftButton(colour: Theme.sell)).accessibilityIdentifier("reply-any") }
                            }.tightRow()
                            Button { desk.sheet = .soldFor(s.id) } label: { Label("Sold…", systemImage: "checkmark.seal.fill").foregroundStyle(.white).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 3) }
                                .mainButton(Theme.sell).buttonBorderShape(.capsule).tightRow().accessibilityIdentifier("sale-sold")
                        }
                    }.listRowBackground(Theme.card)
                } header: { PartHeading(text: stage == .sold ? "Buyers" : stage == .reserved ? "Reserved" : stage.text(nil), symbol: stage == .sold ? "person.2.wave.2.fill" : stage.symbol, colour: Theme.sell) }
            }
        }
    }

    private func sold(_ s: Sale) -> some View {
        let waiting = store.data.buyers(of: s.id).filter { $0.id != s.soldTo && $0.answered != .no }, site = store.data.site(s.soldSite)?.name
        return Section {
            Group {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.sold.map { "Sold for \(Money.text($0))" } ?? "Sold").font(.title3.weight(.semibold))
                    Text([site.map { "on \($0)" }, s.soldTo.isEmpty ? nil : store.data.buyer(s.soldTo).map { "to \($0.title)" }, s.soldAt?.formatted(.dateTime.day().month(.abbreviated))].compactMap { $0 }.joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary)
                    if let g = s.got { Text(g.fee == nil ? "\(Money.text(g.left)) is left before \(site.map { "\($0)'s" } ?? "a") fee, which is not known" : "You got \(Money.text(g.left))").font(.headline).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("sale-got") }
                }.tightRow()
                ForEach(s.up, id: \.self) { id in
                    let name = store.data.site(id)?.name ?? "the site"
                    Spread { Text("Take down the ad on \(name)").fixedSize(horizontal: false, vertical: true) } second: {
                        HStack(spacing: 8) {
                            if let u = store.data.site(id)?.home { Link(destination: u) { Label("Open", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.site(id))).accessibilityLabel("Open \(name)") }
                            Button { withAnimation { edit { $0.setUp(id, false) } } } label: { Text("It is down") }.buttonStyle(SoftButton(colour: Theme.sell)).accessibilityLabel("The ad on \(name) is down").accessibilityIdentifier("down-\(id)")
                        }.fixedSize()
                    }.tightRow()
                }
                ForEach(waiting) { b in
                    Spread { Text("Tell \(b.title) it is sold").fixedSize(horizontal: false, vertical: true) } second: { Button { desk.sheet = .reply(s.id, b.id) } label: { Label("Reply", systemImage: "envelope") }.buttonStyle(SoftButton(colour: Theme.sell)).fixedSize().accessibilityLabel("Reply to \(b.title)") }.tightRow()
                }
                Flow(spacing: 8) {
                    Button { desk.sheet = .soldFor(s.id) } label: { Label("Edit", systemImage: "pencil") }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("sold-edit")
                    Button { edit { $0.unsell() } } label: { Label("Not sold after all", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("sale-unsell")
                }.tightRow()
            }.listRowBackground(Theme.card)
        } header: { PartHeading(text: "Sold", symbol: "checkmark.seal.fill", colour: Theme.sell) }
    }

    @ViewBuilder private func proof(_ s: Sale) -> some View {
        if store.data.sale(s.id) != nil { ProofPart(sale: s, serial: text(\.serial), parcel: text(\.parcel)) }
    }
    @ViewBuilder private func remove(_ s: Sale) -> some View {
        if store.data.sale(s.id) != nil { Section { RemoveButton(text: "Remove this sale") { askRemove = true }.accessibilityIdentifier("sale-remove").tightRow().listRowBackground(Theme.card) } }
    }
}

/// A menu inside a field stands where the other fields' words stand.
struct MenuInField: ViewModifier {
    func body(content: Content) -> some View {
        content.pickerStyle(.menu).tint(.primary).padding(.leading, -12)
            #if os(iOS)
            .padding(.vertical, -7)
            #endif
    }
}

extension Site {
    /// Its front page: the app never guesses where a site's own form for a new ad is.
    var home: URL? { Web.url(address).flatMap { u in u.host().flatMap { URL(string: "https://\($0)") } } ?? URL(string: address.replacingOccurrences(of: Site.mark, with: "")).flatMap { u in u.host().flatMap { URL(string: "https://\($0)") } } }
}

private struct BuyerRow: View {
    var sale: Sale, buyer: Buyer, isReserved: Bool, isSold: Bool
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let facts = [buyer.offer.map { Money.text($0) } ?? "", buyer.comesAt.map { "comes \($0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))" } ?? "", store.data.site(buyer.site)?.name ?? "", buyer.note.trimmed].filter { !$0.isEmpty }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 6) {
            Button { desk.sheet = .buyer(sale.id, buyer.id) } label: {
                HStack(spacing: 10) {
                    IconBadge(symbol: isReserved ? "lock.fill" : "person.fill", colour: isReserved ? Theme.sell : Theme.new, size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(buyer.title).lineLimit(2)
                        if buyer.answered == .no || !facts.isEmpty { Text((buyer.answered == .no ? "You said no" + (facts.isEmpty ? "" : " · ") : "") + facts).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityIdentifier("buyer-\(buyer.id)")
            if !isSold {
                HStack(spacing: 8) {
                    Button { withAnimation { if isReserved { store.release(sale.id) } else { store.answer(buyer.id, .reserved) } } } label: { Text(isReserved ? "Release" : "Reserve") }.buttonStyle(SoftButton(colour: Theme.sell)).accessibilityLabel(isReserved ? "Release: no longer for \(buyer.title)" : "Reserve for \(buyer.title)").accessibilityIdentifier("reserve-\(buyer.id)")
                    Button { desk.sheet = .reply(sale.id, buyer.id) } label: { Label("Reply", systemImage: "envelope") }.buttonStyle(SoftButton(colour: Theme.sell)).accessibilityLabel("Reply to \(buyer.title)").accessibilityIdentifier("reply-\(buyer.id)")
                }.padding(.leading, 44)
            }
        }.tightRow()
    }
}

/// The ad for one site: his title and text in Swedish, to copy.
struct AdPart: View {
    var sale: Sale
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var photos: PhotoBox
    @Environment(\.colorScheme) private var scheme
    @State private var picked = ""
    @State private var copied = ""
    @State private var urls: [URL] = []
    @State private var turning = false
    @State private var note: String?
    private let colour = Color(hex: Paint.pink)
    var body: some View {
        let sites = store.data.sellSites.filter { sale.sites.contains($0.id) }, site = sites.first { $0.id == picked } ?? sites.first
        Section {
            Group {
                if sale.isBlank { Text("Say what you sell, then the ad shows here.").font(.subheadline).foregroundStyle(.secondary).tightRow() }
                else if let site { ad(site, sites) }
                else { Text("Tick a site under Where you sell it.").font(.subheadline).foregroundStyle(.secondary).tightRow() }
            }.listRowBackground(Theme.card)
        } header: { PartHeading(text: "The ad", symbol: "doc.richtext.fill", colour: colour) }
        footer: { if !sale.isBlank, site != nil { Text(sale.open > 0 ? "\(count(sale.open, "question")) not answered yet. A word the app does not know stays as you typed it." : "A word the app does not know stays as you typed it.") } }
    }
    @ViewBuilder private func ad(_ site: Site, _ sites: [Site]) -> some View {
        let now = AdWriter.now(sale, site: site.id), inAd = store.data.photos(of: sale.id).filter(\.goesInAd)
        if sites.count > 1 {
            Picker("Site", selection: Binding(get: { site.id }, set: { picked = $0; copied = "" })) { ForEach(sites) { Text($0.name).tag($0.id) } }.modifier(FewOrMenu(few: sites.count <= 3)).labelsHidden().tightRow().accessibilityIdentifier("ad-site")
        }
        if now.isOld {
            VStack(alignment: .leading, spacing: 6) {
                Text("Price or answers changed since you wrote this.").font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                Flow(spacing: 8) {
                    Button { change { AdWriter.again(&$0, site: site.id) } } label: { Label("Write it again", systemImage: "arrow.clockwise") }.buttonStyle(SoftButton(colour: colour)).accessibilityIdentifier("ad-again")
                    Button { change { AdWriter.keep(&$0, site: site.id) } } label: { Text("Keep mine") }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("ad-keep")
                }
            }.tightRow()
        }
        Field(name: "Title", symbol: "textformat", colour: colour) { TextField("Title", text: Binding(get: { now.title }, set: { v in change { AdWriter.change(&$0, "title", to: v) } }), axis: .vertical).lineLimit(1...3).accessibilityIdentifier("ad-title") }
        Field(name: "Text", symbol: "text.alignleft", colour: colour) { TextField("Text", text: Binding(get: { now.text }, set: { v in change { AdWriter.change(&$0, site.id, to: v) } }), axis: .vertical).lineLimit(3...30).accessibilityIdentifier("ad-text") }
        VStack(alignment: .leading, spacing: 8) {
            Flow(spacing: 8) {
                Button { Clip.copy(now.title); copied = "title" } label: { Label(copied == "title" ? "Copied" : "Copy the title", systemImage: copied == "title" ? "checkmark" : "doc.on.doc") }.buttonStyle(SoftButton(colour: colour)).accessibilityIdentifier("ad-copy-title")
                Button { Clip.copy(now.text); copied = "text" } label: { Label(copied == "text" ? "Copied" : "Copy the text", systemImage: copied == "text" ? "checkmark" : "doc.on.doc") }.buttonStyle(SoftButton(colour: colour)).accessibilityIdentifier("ad-copy-text")
                if !urls.isEmpty {
                    #if os(macOS)
                    Button { NSWorkspace.shared.activateFileViewerSelecting(urls) } label: { Label("\(count(urls.count, "photo")) in Finder", systemImage: "photo.fill") }.buttonStyle(SoftButton(colour: Theme.services)).accessibilityIdentifier("ad-photos")
                    #else
                    ShareLink(items: urls) { Label("Share \(count(urls.count, "photo"))", systemImage: "photo.fill") }.buttonStyle(SoftButton(colour: Theme.services)).accessibilityIdentifier("ad-photos")
                    #endif
                }
                if let u = site.home { Link(destination: u) { Label("Open \(site.name)", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.site(site.id))).accessibilityIdentifier("ad-open") }
                if Describer.canWriteSwedish { Button { turn(now.title, now.text, site.id) } label: { Label(turning ? "Writing…" : "Put my words into Swedish", systemImage: "character.bubble.fill") }.buttonStyle(SoftButton(colour: colour)).disabled(turning).accessibilityIdentifier("ad-swedish") }
                if now.isOwn, !now.isOld { Button { change { AdWriter.again(&$0, site: site.id) } } label: { Label("The app's words again", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("ad-reset") }
            }
            if urls.count < inAd.count, !store.isTestRun { Text("\(urls.count) of \(count(inAd.count, "photo")) here, the rest comes from iCloud.").font(.subheadline).foregroundStyle(.secondary) }
            if let note { Text(note).font(.subheadline).foregroundStyle(.secondary) }
        }.tightRow()
            .task(id: inAd.map(\.id)) {
                // On another device the pictures come one by one from iCloud.
                for wait in [0.0, 2, 4, 8, 15, 30, 60, 120] {
                    if wait > 0 { guard (try? await Task.sleep(for: .seconds(wait))) != nil else { return } }
                    urls = await photos.urls(inAd, store: store)
                    if urls.count == inAd.count { return }
                }
            }
        if sale.soldAt == nil {
            Toggle(isOn: Binding(get: { sale.up.contains(site.id) }, set: { on in withAnimation { change { $0.setUp(site.id, on) } } })) { Text("The ad is up on \(site.name)") }.tint(Theme.sell).tightRow().accessibilityIdentifier("ad-up")
        }
    }
    private func change(_ body: (inout Sale) -> Void) { copied = ""; note = nil; desk.editSale(sale.id, store, body) }
    /// Apple's model on the device. What he had typed stays unless the answer holds every number of it.
    private func turn(_ title: String, _ text: String, _ site: String) {
        turning = true; note = nil
        let id = sale.id
        Task {
            let r = await Describer.swedish(title: title, text: text)
            turning = false
            guard sale.id == id, let now = desk.sale(id, store).map({ AdWriter.now($0, site: site) }), now.title == title, now.text == text else { return }
            if let r { change { AdWriter.change(&$0, "title", to: r.title); AdWriter.change(&$0, site, to: r.text) }; note = "Read it once before you copy it." } else { note = "That did not work just now. Your text is as it was." }
        }
    }
}
private struct FewOrMenu: ViewModifier {
    var few: Bool
    func body(content: Content) -> some View { if few { content.pickerStyle(.segmented) } else { content.pickerStyle(.menu) } }
}

/// What he can show if something is said afterwards.
struct ProofPart: View {
    var sale: Sale
    @Binding var serial: String
    @Binding var parcel: String
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @State private var copied = false
    private let colour = Color(hex: Paint.brown)
    var body: some View {
        Section {
            Group {
                PhotoGrid(sale: sale, shots: sale.sends ? Shot.proofs : [.serial, .receipt], many: false).tightRow()
                Field(name: "Serial number", symbol: "number", colour: colour) { TextField("Serial number", text: $serial, prompt: Text("Only you see it")).addressPad().accessibilityIdentifier("sale-serial") }
                if sale.sends || !sale.parcel.isEmpty {
                    Field(name: "Parcel number", symbol: "shippingbox.fill", colour: colour) { TextField("Parcel number", text: $parcel, prompt: Text("From the parcel receipt")).addressPad().accessibilityIdentifier("sale-parcel") }
                    Toggle(isOn: Binding(get: { sale.sentAt != nil }, set: { on in desk.editSale(sale.id, store) { $0.sentAt = on ? .stamp : nil; if $0.soldAt != nil, $0.pickup { $0.soldFreight = on ? max(0, $0.freight ?? 0) : 0 } } })) { Text(sale.sentAt.map { "Sent \($0.formatted(.dateTime.day().month(.abbreviated)))" } ?? "Sent") }.tint(colour).tightRow().accessibilityIdentifier("sale-sent")
                }
                Button { Clip.copy(SaleProof.facts(sale, buyer: store.data.buyer(sale.soldTo) ?? store.data.reserved(sale.id), photos: store.data.photos(of: sale.id), siteName: store.data.site(sale.soldSite)?.name ?? "")); copied = true } label: { Label(copied ? "Copied" : "Copy it all, in Swedish", systemImage: copied ? "checkmark" : "doc.on.doc") }.buttonStyle(SoftButton(colour: colour)).tightRow().accessibilityIdentifier("proof-copy")
            }.listRowBackground(Theme.card)
        } header: { PartHeading(text: "Proof", symbol: "archivebox.fill", colour: colour) } footer: { Text("Stays with the sale, not in the ad.") }
        .onChange(of: sale) { copied = false }
    }
}
