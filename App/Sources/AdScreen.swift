import SwiftUI
import ReuseCore

/// One ad inside the app: its pictures, its own words, what it costs, how risky it is, and what to do with it.
struct AdPage: View {
    /// The ad as it was tapped; the list on Results keeps it up to date.
    var first: Hit
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var over: Sheet?
    @State private var askRemove: String?

    private var hit: Hit { desk.hits.first { $0.id == first.id } ?? first }

    var body: some View {
        let hit = hit, thing = desk.thing(store), usual = thing.sites.contains(Site.tradera.id) ? market.found[thing.id]?.usual(for: thing) : nil
        NavigationStack {
            Form {
                if !hit.pictures.isEmpty { Section { pictures(hit.pictures) }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                Section {
                    HStack(spacing: 6) {
                        IconBadge(symbol: Paint.symbol(site: hit.siteID), colour: Theme.site(hit.siteID), size: 22)
                        Text([store.data.site(hit.siteID)?.name ?? "Another site", hit.seller, hit.city].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                    }.tightRow().accessibilityElement(children: .combine)
                    AdFacts(hit: hit, whole: true).tightRow().accessibilityElement(children: .combine).accessibilityIdentifier("ad-facts")
                    if hit.bid != nil { bid(hit, thing).tightRow() }
                    StandLine(mark: store.mark(hit, of: thing.id), isAway: hit.isAway, hasEnded: hit.hasEnded).tightRow()
                    Flow(spacing: 8) {
                        if let url = Web.url(hit.link) { Link(destination: url) { Label("See the ad", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("ad-open") }
                        KeepButton(hit: hit, thingID: thing.id)
                        AdMenu(hit: hit, thingID: thing.id, open: { over = $0 }, hidden: { dismiss() }, remove: { askRemove = $0 })
                    }.tightRow()
                }
                Section {
                    if hit.isAsking { HitSign(hit: hit).tightRow(); QuestionRow(hit: hit).tightRow() }
                    else if hit.checking { HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Checking…").foregroundStyle(.secondary) }.tightRow() }
                    else {
                        Button { over = .risk(hit) } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 5) { RiskSign(level: hit.risk.level); ForEach(hit.risk.reasons, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true) } }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).tightRow().accessibilityHint("Shows all reasons and what to do").accessibilityIdentifier("ad-risk")
                    }
                    if let usual, let p = hit.price, hit.fault == nil { PriceRange(usual: usual, price: p).tightRow() }
                } header: { PartHeading(text: "Risk", symbol: "shield.lefthalf.filled", colour: Theme.item) }
                Section {
                    if !hit.has.isEmpty { Label("Has \(hit.has.joined(separator: ", "))", systemImage: "star.fill").font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.pink), scheme)).tightRow() }
                    let missing = Search.wishes(thing).filter { !hit.has.contains($0) }
                    if !missing.isEmpty, !hit.about.trimmed.isEmpty { Text("Does not say: \(missing.joined(separator: ", "))").font(.subheadline).foregroundStyle(.secondary).tightRow() }
                    if hit.about.trimmed.isEmpty {
                        if case .find(let id) = hit.source { Button { over = .find(id) } label: { Label("Paste the ad's own words", systemImage: "doc.on.clipboard") }.tightRow() }
                        else { Text("The ad says nothing more.").foregroundStyle(.secondary).tightRow() }
                    } else { Text(marked(hit.about.trimmed)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).tightRow().accessibilityIdentifier("ad-text") }
                } header: { PartHeading(text: "What the ad says", symbol: "doc.text.fill", colour: Theme.new) }
            }
            .formStyle(.grouped).tightPage().navigationTitle("The ad").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("ad-done") } }
        }
        .macSheet(width: 560, height: 660).screenID("ad-sheet")
        .sheet(item: $over) { SheetContent(sheet: $0) }
        .confirmationDialog("Remove this ad?", isPresented: Binding(get: { askRemove != nil }, set: { if !$0 { askRemove = nil } }), titleVisibility: .visible, presenting: askRemove) { id in
            Button("Remove", role: .destructive) { if store.removeFind(id) { dismiss() } }
            Button("Cancel", role: .cancel) {}
        }
        // Removed on its Edit page, or on another device.
        .onChange(of: store.data.finds) { if case .find(let id) = first.source, store.data.find(id) == nil { over = nil; dismiss() } }
    }

    private func pictures(_ list: [String]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(list.prefix(20).enumerated()), id: \.offset) { i, p in
                    if let url = Web.url(p) {
                        AsyncImage(url: url) { phase in
                            if let image = phase.image { image.resizable().scaledToFit() }
                            else { RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.wash(Theme.site(hit.siteID), scheme)).frame(width: 280).overlay { if phase.error != nil { Text("No picture").foregroundStyle(.secondary) } else { ProgressView() } } }
                        }
                        .frame(height: 280).clipShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)).accessibilityLabel("Picture \(i + 1) of \(min(20, list.count))")
                    }
                }
            }
        }
    }
    /// His highest bid: worked out, until he types his own.
    private func bid(_ hit: Hit, _ thing: Thing) -> some View {
        let own = store.mark(hit, of: thing.id)?.bidMost
        return VStack(alignment: .leading, spacing: 4) {
            Field(name: "My highest bid", symbol: "hand.raised.fill", colour: Theme.results) {
                HStack(spacing: 8) {
                    NumberField(name: "My highest bid", prompt: own == nil ? hit.bidMost.map { Money.text($0).replacingOccurrences(of: "\u{00A0}kr", with: "") } ?? "Not known" : "", value: Binding(get: { store.mark(hit, of: thing.id)?.bidMost }, set: { v in store.mark(hit, of: thing.id) { $0.bidMost = v } })).accessibilityIdentifier("ad-bid")
                    Text("kr").foregroundStyle(.secondary)
                    if own != nil { Button { store.mark(hit, of: thing.id) { $0.bidMost = nil } } label: { Label("Work it out", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("ad-bid-reset") }
                }
            }
            if own == nil, hit.bidMost == nil { Text("Too few sales to work it out.").font(.footnote).foregroundStyle(.secondary) }
        }
    }
    /// The ad's words, with what often goes with fraud in bold red.
    private func marked(_ text: String) -> AttributedString {
        var a = AttributedString(text)
        for w in Alarm.found(text) { if let r = a.range(of: w.quote) { a[r].foregroundColor = .red; a[r].font = .body.bold() } }
        return a
    }
}

/// Where it stands, the price that was agreed, and a note.
struct StandSheet: View {
    var hit: Hit
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @State private var stand = Stand.none
    @State private var agreed: Int?
    @State private var note = ""
    @State private var start: (Stand, Int?, String) = (.none, nil, "")
    @State private var loaded = false
    var body: some View {
        SavePage(title: "Where it stands", id: "stand", changed: loaded && (stand != start.0 || agreed != start.1 || note != start.2), action: save) {
            Section {
                Picker(selection: $stand) { ForEach(Stand.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) } } label: { HStack(spacing: 10) { IconBadge(symbol: "flag.fill", colour: Theme.item, size: 34); Text("Now") } }.tightRow().accessibilityIdentifier("stand-pick")
                Field(name: "Price agreed or paid", symbol: "banknote.fill", colour: Theme.results) { HStack { NumberField(name: "Price agreed or paid", prompt: "None yet", value: $agreed).accessibilityIdentifier("stand-price"); Text("kr").foregroundStyle(.secondary) } }
                Field(name: "Note", symbol: "note.text", colour: Theme.new) { TextField("Note", text: $note, prompt: Text("For example: can come on Saturday"), axis: .vertical).lineLimit(2...8).accessibilityIdentifier("stand-note") }
            } header: { Text(hit.title).textCase(nil) }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let m = store.mark(hit, of: desk.thing(store).id)
            stand = m?.stands ?? .none; agreed = m?.agreed; note = m?.note ?? ""; start = (stand, agreed, note)
        }
    }
    /// Only what he changed here is written: what another device said meanwhile stays.
    private func save() -> Bool {
        store.mark(hit, of: desk.thing(store).id) { m in
            if stand != start.0 { m.stand = stand.rawValue }
            if agreed != start.1 { m.agreed = agreed }
            if note != start.2 { m.note = note.trimmed }
        }
    }
}

/// A Swedish message to the seller: the questions that are open, or an offer. He copies it and sends it himself.
struct LetterSheet: View {
    var hit: Hit
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    enum Kind { case questions, offer }
    @State private var kind = Kind.questions
    @State private var text = ""
    @State private var sum: Int?
    @State private var copied = false
    @State private var loaded = false

    var body: some View {
        let thing = desk.thing(store), stand = store.mark(hit, of: thing.id)?.stands ?? .none
        NavigationStack {
            Form {
                Section {
                    // Tradera's auctions have a price of their own: no offer there.
                    if hit.bid == nil { Picker("Message", selection: $kind) { Text("Questions").tag(Kind.questions); Text("An offer").tag(Kind.offer) }.pickerStyle(.segmented).labelsHidden().tightRow().accessibilityIdentifier("letter-kind") }
                    if kind == .offer { Field(name: "Your offer", symbol: "banknote.fill", colour: Theme.results) { HStack { NumberField(name: "Your offer", prompt: "How much?", value: $sum).accessibilityIdentifier("letter-sum"); Text("kr").foregroundStyle(.secondary) } } }
                }
                Section {
                    TextField("Message", text: $text, axis: .vertical).lineLimit(6...30).textFieldStyle(.plain).labelsHidden().tightRow().accessibilityIdentifier("letter-text")
                } footer: { Text("In Swedish. Change what you like.") }
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Button { Clip.copy(text); withAnimation { copied = true } } label: { Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc").foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 3) }.mainButton().buttonBorderShape(.capsule).accessibilityIdentifier("letter-copy")
                        if copied {
                            Flow(spacing: 8) {
                                if let url = Web.url(hit.link) { Link(destination: url) { Label("Open the ad to send it", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.results)) }
                                if stand == .none { Button { store.mark(hit, of: thing.id) { $0.stand = Stand.asked.rawValue } } label: { Label("Mark as asked", systemImage: Stand.asked.symbol) }.buttonStyle(SoftButton(colour: Theme.item)).accessibilityIdentifier("letter-asked") }
                                else { StandLine(mark: store.mark(hit, of: thing.id)) }
                            }
                        }
                    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            .formStyle(.grouped).tightPage().navigationTitle("Write to the seller").inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("letter-done") } }
        }
        .macSheet().screenID("letter-sheet")
        .onAppear {
            guard !loaded else { return }
            loaded = true
            sum = Letter.fair(asked: hit.price, usual: usual?.price)
            write()
        }
        .onChange(of: kind) { write() }
        .onChange(of: sum) { if kind == .offer { write() } }
        .onChange(of: text) { copied = false }
    }
    private var usual: Usual? { let t = desk.thing(store); return market.found[t.id]?.usual(for: t) }
    private func write() {
        let t = desk.thing(store), f: Find? = if case .find(let id) = hit.source { store.data.find(id) } else { nil }
        let words = hit.title + " " + hit.about
        text = kind == .offer ? Letter.offer(title: hit.title, kr: sum, meets: f?.meets == true)
            : Letter.questions(title: hit.title, missing: hit.questions, pays: f != nil && f!.knownSeller != .shop && [.open, .unsaid, .first].contains(f!.payment), wishes: Search.wishes(t).filter { !hit.has.contains($0) }, hasPrice: hit.price != nil || hit.bid != nil, fault: hit.fault,
                               cheap: hit.price.flatMap { p in usual.map { Double(p) < Double($0.price) * 0.6 } } ?? false, year: t.yearFrom != nil && words.range(of: #"\b(19|20)\d{2}\b"#, options: .regularExpression) == nil)
    }
}

/// The short page before the money leaves, for this ad.
struct BeforePaySheet: View {
    var hit: Hit
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var wrong = false
    var body: some View {
        let f: Find? = if case .find(let id) = hit.source { store.data.find(id) } else { nil }
        let onTradera = hit.siteID == Site.tradera.id && !hit.falseSite
        let lines = BeforePay.lines(site: hit.siteID, siteName: store.data.site(hit.siteID)?.name ?? "the site", pay: f?.payment, meets: f?.meets, isShop: hit.isShop, isAuctionSite: onTradera, falseSite: hit.falseSite)
        NavigationStack {
            Form {
                Section {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, l in HStack(alignment: .firstTextBaseline, spacing: 10) { NumberSign(n: i + 1, colour: Theme.results); Text(l).fixedSize(horizontal: false, vertical: true) }.tightRow() }
                } header: { Text(hit.title).textCase(nil) }
                Section {
                    HStack { HitSign(hit: hit); Spacer(minLength: 0) }.tightRow()
                    if !hit.isAsking { ForEach(hit.risk.raised, id: \.self) { Text($0).font(.subheadline).fixedSize(horizontal: false, vertical: true).tightRow() } }
                }
                Section { Button { wrong = true } label: { Label("Paid already, and it went wrong?", systemImage: "phone.arrow.up.right.fill") }.tightRow().accessibilityIdentifier("pay-wrong") }
            }
            .formStyle(.grouped).tightPage().navigationTitle("Before you pay").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("pay-done") } }
        }
        .macSheet().screenID("pay-sheet")
        .sheet(isPresented: $wrong) { SheetContent(sheet: .wrong(hit)) }
    }
}

/// After a fraud: four steps in order, with what the app has kept about the ad.
struct WrongSheet: View {
    var hit: Hit?
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var copied = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    step(1, "Call your bank now", "Say it was fraud. They can block your card, Swish and BankID, and try to stop the payment. The number is on your card.")
                    step(2, "Keep everything", "Do not delete the chat or the payment. Take pictures of the ad and of what was said.")
                    step(3, "Report it to the site", "The site can close the seller’s account and keep the ad for the police.")
                    HStack(alignment: .top, spacing: 10) {
                        NumberSign(n: 4, colour: Theme.results)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Report it to the police, 114 14").font(.headline)
                            Text("In danger right now: 112.").font(.subheadline).foregroundStyle(.secondary)
                            Flow(spacing: 8) {
                                #if os(iOS)
                                Button { if let u = URL(string: "tel:11414") { openURL(u) } } label: { Label("Call 114 14", systemImage: "phone.fill") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("wrong-call")
                                #endif
                                Button { if let u = URL(string: "https://polisen.se") { openURL(u) } } label: { Label("polisen.se", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.results))
                            }
                        }
                    }.tightRow()
                }
                if let hit {
                    Section {
                        Text(facts(hit)).font(.subheadline).textSelection(.enabled).tightRow().accessibilityIdentifier("wrong-facts")
                        Button { Clip.copy(facts(hit)); copied = true } label: { Label(copied ? "Copied" : "Copy all", systemImage: copied ? "checkmark" : "doc.on.doc") }.buttonStyle(SoftButton(colour: Theme.item)).tightRow().accessibilityIdentifier("wrong-copy")
                    } header: { PartHeading(text: "What the app has kept", symbol: "doc.text.fill", colour: Theme.new) }
                }
            }
            .formStyle(.grouped).tightPage().navigationTitle("If it went wrong").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("wrong-done") } }
        }
        .macSheet().screenID("wrong-sheet")
    }
    private func step(_ n: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            NumberSign(n: n, colour: Theme.results)
            VStack(alignment: .leading, spacing: 1) { Text(title).font(.headline); Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }.tightRow()
    }
    private func facts(_ h: Hit) -> String {
        let m = store.mark(h, of: desk.thing(store).id), day = { (d: Date) in d.formatted(date: .long, time: .shortened) }
        let added: Date? = if case .find(let id) = h.source { store.data.find(id)?.meta.createdAt } else { nil }
        var out = ["Ad: \(h.title)", "Site: \(store.data.site(h.siteID)?.name ?? "Another site")"]
        if !h.link.isEmpty { out.append("Link: \(h.link)") }
        if let p = h.price { out.append("Price: \(Money.text(p))") } else if let b = h.bid { out.append("Bid: \(Money.text(b))") }
        if !h.seller.isEmpty { out.append("Seller: \(h.seller)") }
        if let a = m?.agreed { out.append("Agreed or paid: \(Money.text(a))") }
        if let m, let at = m.standAt { out.append("\(m.stands.title): \(day(at))") }
        if let n = m?.note.trimmed, !n.isEmpty { out.append("Note: \(n)") }
        if let added { out.append("Added to the app: \(day(added))") }
        if !h.about.trimmed.isEmpty { out.append("The ad's words:\n\(h.about.trimmed)") }
        return out.joined(separator: "\n")
    }
}

/// Two or three ads next to each other.
struct CompareSheet: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var chosen: [String] = []
    @State private var over: Sheet?
    @State private var loaded = false

    var body: some View {
        let hits = desk.hits, ads = chosen.compactMap { id in hits.first { $0.id == id } }, wishes = Search.wishes(desk.thing(store))
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if ads.count >= 2 {
                        // With very large text the columns get their width and the table is moved sideways.
                        if textSize.isAccessibilitySize { ScrollView(.horizontal) { table(ads, wishes).frame(width: CGFloat(ads.count) * 300) } } else { table(ads, wishes) }
                    } else { Text("Choose two or three ads.").font(.headline).padding(.top, 4) }
                    PartHeading(text: "Which ones", symbol: "checklist.checked", colour: Theme.results)
                    VStack(spacing: 0) {
                        ForEach(hits) { h in
                            let on = chosen.contains(h.id), full = chosen.count >= 3 && !on
                            Button { if on { chosen.removeAll { $0 == h.id } } else if !full { chosen.append(h.id) } } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: on ? "checkmark.square.fill" : "square").font(.title3).foregroundStyle(on ? AnyShapeStyle(Theme.results) : AnyShapeStyle(.secondary))
                                    Text(h.title).lineLimit(2).multilineTextAlignment(.leading)
                                    Spacer(minLength: 8)
                                    if let p = h.price ?? h.bid { Text(Money.text(p)).foregroundStyle(.secondary).monospacedDigit() }
                                }.padding(.horizontal, 10).padding(.vertical, 7).contentShape(Rectangle()).opacity(full ? 0.5 : 1)
                            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityHint(full ? "Three are chosen already" : "").accessibilityIdentifier("compare-\(h.id)")
                            if h.id != hits.last?.id { Divider().padding(.leading, 42) }
                        }
                    }.background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                }.padding(12)
            }
            .background(Theme.page).navigationTitle("Side by side").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("compare-done") } }
        }
        .macSheet(width: 640, height: 620).screenID("compare-sheet")
        .sheet(item: $over) { SheetContent(sheet: $0) }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            // What he kept comes first; the top of the list fills up to two.
            chosen = Array(hits.filter(\.isKept).map(\.id).prefix(3))
            for h in hits where chosen.count < 2 && !chosen.contains(h.id) { chosen.append(h.id) }
        }
    }

    private func table(_ ads: [Hit], _ wishes: [String]) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow { ForEach(ads) { h in
                Button { over = .ad(h) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        if let url = (h.pictures.first ?? h.picture).flatMap(Web.url) {
                            Color.clear.frame(height: 84).overlay { AsyncImage(url: url) { p in if let i = p.image { i.resizable().scaledToFill() } else { Theme.wash(Theme.site(h.siteID), scheme) } } }.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).accessibilityHidden(true)
                        } else { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.wash(Theme.site(h.siteID), scheme)).frame(height: 84).overlay { Image(systemName: Paint.symbol(site: h.siteID)).font(.title).foregroundStyle(Theme.ink(Theme.site(h.siteID), scheme)) } }
                        HStack(alignment: .top, spacing: 3) { Text(h.title).font(.subheadline.weight(.semibold)).lineLimit(3).multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 3) }
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Open \(h.title)")
            } }
            line("Price", ads) { h in Text(h.price.map { Money.text($0) } ?? h.bid.map { "Bid \(Money.text($0))" } ?? "Not known").font(.headline) }
            line("With fee and freight", ads) { h in Text(h.cost.map { $0.pickupOnly ? "\(Money.text($0.price)), pick-up" : $0.freight == nil ? "\(Money.text($0.total)) and freight" : Money.text($0.total) } ?? "Not known") }
            if ads.contains(where: { $0.compared != nil }) { line("Against the usual price", ads) { h in Text(h.compared ?? "Not compared") } }
            line("Risk", ads) { h in ViewThatFits(in: .horizontal) { HitSign(hit: h); Text(h.isAsking ? "\(count(h.questions.count, "answer")) missing" : h.risk.level.title) } }
            ForEach(wishes, id: \.self) { w in
                line(w, ads) { h in if h.has.contains(w) { Label("Yes", systemImage: "star.fill").foregroundStyle(Theme.ink(Color(hex: Paint.pink), scheme)) } else { Text("Does not say").foregroundStyle(.secondary) } }
            }
            line("Seller", ads) { h in Text(h.seller.isEmpty ? { if case .find(let id) = h.source { store.data.find(id)?.knownSeller.title ?? "Not known" } else { "Not known" } }() : h.seller) }
        }
        .font(.subheadline).padding(10).background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)).accessibilityElement(children: .contain).accessibilityIdentifier("compare-table")
    }
    @ViewBuilder private func line(_ name: String, _ ads: [Hit], @ViewBuilder _ value: @escaping (Hit) -> some View) -> some View {
        Divider()
        GridRow { Text(name).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink(Theme.results, scheme)).gridCellColumns(ads.count) }.padding(.bottom, -6)
        GridRow { ForEach(ads) { h in value(h).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).accessibilityLabel("\(name), \(h.title)") } }
    }
}

// MARK: - Small helpers

/// A step's number in a full-colour circle.
struct NumberSign: View {
    var n: Int, colour: Color
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 26
    var body: some View { Text("\(n)").font(.subheadline.weight(.bold)).foregroundStyle(.white).frame(width: min(size, 40), height: min(size, 40)).background(colour, in: Circle()).accessibilityLabel("Step \(n)") }
}
enum Clip {
    static func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

/// How to bring an ad home, as small drawn screens: on the phone with Share, on the Mac from the address line.
struct HowToCopy: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            #if os(iOS)
            place("Blocket", "blocket", "Open the ad and tap Share.", [("square.and.arrow.up", "Share"), ("link", "Copy link"), ("doc.on.clipboard", "Paste here")])
            place("Marketplace", "marketplace", "Open the ad and tap Share.", [("arrowshape.turn.up.right.fill", "Share"), ("link", "Copy link"), ("doc.on.clipboard", "Paste here")])
            Text("Shorter: tap Share, then Reuse. The ad comes by itself.").font(.subheadline).fixedSize(horizontal: false, vertical: true)
            #else
            place("Blocket", "blocket", "Open the ad in your browser.", [("cursorarrow.click", "Click the address"), ("command", "Press ⌘C"), ("doc.on.clipboard", "Paste here")])
            place("Marketplace", "marketplace", "Open the ad in your browser.", [("cursorarrow.click", "Click the address"), ("command", "Press ⌘C"), ("doc.on.clipboard", "Paste here")])
            #endif
        }.accessibilityElement(children: .contain).accessibilityIdentifier("find-how-pictures")
    }
    private func place(_ name: String, _ id: String, _ line: String, _ steps: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) { IconBadge(symbol: Paint.symbol(site: id), colour: Theme.site(id), size: 22); Text(name).font(.subheadline.weight(.semibold)); Text(line).font(.footnote).foregroundStyle(.secondary) }
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    VStack(spacing: 5) {
                        MiniScreen(symbol: s.0, colour: i == 2 ? Theme.item : Theme.site(id), foot: i == 1)
                        Text("\(i + 1). \(s.1)").font(.footnote).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                }
            }
        }
    }
}
/// A small drawn screen with the one thing to tap in full colour.
private struct MiniScreen: View {
    var symbol: String, colour: Color, foot: Bool
    var body: some View {
        ZStack(alignment: foot ? .bottom : .topTrailing) {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.page).stroke(.secondary.opacity(0.5), lineWidth: 1.5)
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 4).fill(.quaternary).frame(height: 24)
                Capsule().fill(.quaternary).frame(width: 34, height: 5); Capsule().fill(.quaternary).frame(width: 24, height: 5)
            }.padding(9).frame(maxHeight: .infinity, alignment: .top)
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: 34, height: 34).background(colour, in: RoundedRectangle(cornerRadius: 10, style: .continuous)).padding(6)
        }.frame(width: 76, height: 84).accessibilityHidden(true)
    }
}

/// Three pictures at the first start, on one page: he sees all of it at once and can leave at any time.
struct WelcomeSheet: View {
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var page = 0
    private let pages: [(String, String, String)] = [
        ("Say what you want", "One sentence is enough. The app finds the search words and your price limit in it.", "text.quote"),
        ("Look", "Tradera is searched inside the app, with the usual price and the risk of each ad. The other sites open with your search filled in.", "magnifyingglass"),
        ("Bring good ads home", "Copy an ad’s link on Blocket or Marketplace and paste it on Results. Then all of them stand in one list.", "tray.and.arrow.down.fill"),
    ]
    var body: some View {
        let p = pages[page]
        VStack(spacing: 18) {
            HStack { Spacer(); Button("Skip") { dismiss() }.accessibilityIdentifier("welcome-skip") }
            Spacer(minLength: 0)
            picture.frame(height: 250).frame(maxWidth: 340).accessibilityHidden(true)
            Text(p.0).font(.title.weight(.bold)).multilineTextAlignment(.center)
            Text(p.1).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 7) { ForEach(0..<3, id: \.self) { i in Circle().fill(i == page ? Theme.results : Color.secondary.opacity(0.3)).frame(width: 8, height: 8) } }.accessibilityLabel("Picture \(page + 1) of 3")
            HStack(spacing: 10) {
                if page > 0 { Button("Back") { withAnimation { page -= 1 } }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("welcome-back") }
                Button { if page < 2 { withAnimation { page += 1 } } else { dismiss(); desk.tab = .item; desk.askWords += 1 } } label: { Text(page < 2 ? "Next" : "Start").foregroundStyle(.white).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 5) }
                    .mainButton().buttonBorderShape(.capsule).accessibilityIdentifier("welcome-next")
            }
        }
        .padding(18).background(Theme.page).macSheet(width: 460, height: 600).screenID("welcome-sheet")
    }
    @ViewBuilder private var picture: some View {
        switch page {
        case 0:
            VStack(alignment: .leading, spacing: 12) {
                card { HStack(spacing: 10) { IconBadge(symbol: "text.quote", colour: Theme.item, size: 38); Text("A blue armchair, at most 900 kr").font(.headline) } }
                HStack(spacing: 8) { chip("blue", Theme.services); chip("armchair", Theme.services); chip("armchair → fåtölj", Color(hex: Paint.pink)) }
                card { HStack(spacing: 10) { IconBadge(symbol: "banknote.fill", colour: Theme.results, size: 38); Text("Up to 900 kr").font(.headline) } }
            }
        case 1:
            VStack(spacing: 10) { ad("tradera", "Armchair, blue wool", "650 kr", .low); ad("tradera", "Blue armchair", "890 kr", .some); HStack(spacing: 8) { ForEach(["blocket", "marketplace", "mresell"], id: \.self) { IconBadge(symbol: Paint.symbol(site: $0), colour: Theme.site($0), size: 40) }; Image(systemName: "arrow.up.right.square").font(.title2).foregroundStyle(.secondary) } }
        default:
            VStack(spacing: 10) {
                HStack(spacing: 12) { IconBadge(symbol: Paint.symbol(site: "blocket"), colour: Theme.site("blocket"), size: 54); Image(systemName: "arrow.right").font(.title2.weight(.bold)).foregroundStyle(.secondary); IconBadge(symbol: "doc.on.clipboard", colour: Theme.item, size: 54); Image(systemName: "arrow.right").font(.title2.weight(.bold)).foregroundStyle(.secondary); IconBadge(symbol: "list.bullet.rectangle.portrait.fill", colour: Theme.results, size: 54) }
                ad("blocket", "Armchair from the 60s", "500 kr", .low); ad("tradera", "Armchair, blue wool", "650 kr", .low)
            }
        }
    }
    private func card(@ViewBuilder _ content: () -> some View) -> some View { content().padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)) }
    private func chip(_ t: String, _ c: Color) -> some View { Text(t).font(.subheadline.weight(.medium)).lineLimit(1).foregroundStyle(Theme.ink(c, scheme)).padding(.horizontal, 10).padding(.vertical, 5).background(Theme.wash(c, scheme), in: Capsule()) }
    private func ad(_ site: String, _ title: String, _ price: String, _ risk: Risk.Level) -> some View {
        card { HStack(spacing: 10) { IconBadge(symbol: Paint.symbol(site: site), colour: Theme.site(site), size: 34); VStack(alignment: .leading, spacing: 0) { Text(title).font(.subheadline.weight(.semibold)).lineLimit(1); Text(price).font(.subheadline) }; Spacer(minLength: 4); RiskSign(level: risk) } }
    }
}
