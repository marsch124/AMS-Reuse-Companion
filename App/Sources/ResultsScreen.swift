import SwiftUI
import ReuseCore

/// What was found: the two prices to judge by in one band, the other sites to open, and one list of ads.
struct ResultsScreen: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @Environment(\.dynamicTypeSize) private var textSize
    private var big: Bool { textSize.isAccessibilitySize }
    @AppStorage("sortOrder") private var order = HitOrder.risk
    private var hits: [Hit] { desk.hits }
    @State private var hidden: [Hit] = []
    @State private var showHidden = false
    @State private var seeing = false
    @State private var removing: String?
    /// Goes up when an auction in the list has ended, so it leaves by itself.
    @State private var clock = 0
    @Environment(\.openURL) private var openURL

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    private var isPhone: Bool { width == .compact }
    #endif

    private struct Input: Equatable { var thing: Thing; var finds: [Find]; var found: Found?; var order: HitOrder; var readingSold: Bool; var readingRatings: Bool; var sites: [Site]; var marks: [String: Mark]; var clock: Int }

    var body: some View {
        let thing = desk.thing(store), found = market.hasKey ? market.found[thing.id] : nil, busy = market.busy.contains(thing.id)
        let input = Input(thing: thing, finds: store.data.finds(of: thing.id), found: thing.sites.contains(Site.tradera.id) ? found : nil, order: order, readingSold: market.readingSold.contains(thing.id), readingRatings: (market.readingRatings[thing.id] ?? 0) > 0, sites: store.data.sites, marks: store.data.marks(of: thing.id), clock: clock)
        content(thing, found, busy)
        .background(Theme.page)
        .navigationTitle(thing.title)
        #if os(macOS)
        .navigationSubtitle(hits.isEmpty ? "" : count(hits.count, "result"))
        #endif
        .inlineTitle()
        .toolbar {
            #if os(iOS)
            if isPhone { ToolbarItem(placement: .topBarLeading) { ItemsMenu() } }
            else { ToolbarItem { Button { desk.sheet = .settings } label: { Label("Settings", systemImage: "gearshape") }.accessibilityIdentifier("open-settings") } }
            #endif
        }
        .onChange(of: input, initial: true) { old, i in
            func list(hidden: Bool) -> [Hit] {
                Results.hits(thing: i.thing, finds: i.finds, listings: i.found?.listings ?? [], ratings: i.found?.ratings ?? [:], usual: i.found?.usual(for: i.thing), sites: ReuseData(sites: i.sites), marks: i.marks, details: i.found?.details ?? [:], before: i.found?.before, hidden: hidden, order: i.order, readingSold: i.readingSold, readingRatings: i.readingRatings)
            }
            let new = list(hidden: false)
            hidden = i.marks.values.contains(where: \.hidden) ? list(hidden: true) : []
            if hidden.isEmpty { showHidden = false }
            // The risks and the ads' own pages arrive in groups: the list stays still until all are in, then it is sorted once.
            let reading = i.readingSold || i.readingRatings, same = old.order == i.order && old.thing.id == i.thing.id && !hits.isEmpty
            let onlyDetails = same && old.found?.details != i.found?.details && old.found?.listings == i.found?.listings && old.marks == i.marks && old.finds == i.finds && old.thing == i.thing
            if reading && same || onlyDetails && !(old.readingRatings || old.readingSold) { desk.hits = Results.held(new, as: hits.map(\.id)) }
            else if old.readingRatings || old.readingSold { withAnimation { desk.hits = new } }
            else { desk.hits = new }
        }
        // He has the list before him: the next search says what is new since now.
        .task(id: "\(thing.id) \(found?.at.timeIntervalSince1970 ?? 0) \(seeing)") {
            guard seeing, found != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, market.isInFront, desk.sheet != .list { market.looked(thing.id) }
        }
        .onAppear { seeing = true }.onDisappear { seeing = false }
        .onChange(of: order) { market.sorted(thing) }
        .task(id: hits.compactMap(\.ends).min()) {
            guard let next = hits.compactMap(\.ends).min() else { return }
            try? await Task.sleep(for: .seconds(max(1, next.timeIntervalSinceNow + 1)))
            if !Task.isCancelled { clock += 1 }
        }
        .confirmationDialog("Remove this ad?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { id in
            Button("Remove", role: .destructive) { _ = store.removeFind(id) }
            Button("Cancel", role: .cancel) {}
        }
        .screenID("results-screen")
    }

    private func content(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if thing.isBlank {
                    ContentUnavailableView {
                        Label("Nothing to look for yet", systemImage: "magnifyingglass")
                    } actions: {
                        Button { desk.tab = .item; desk.askWords += 1 } label: { Label("Say what you want", systemImage: "text.quote") }.mainButton().padding(.top, 10).accessibilityIdentifier("results-start")
                    }
                    .padding(.top, 60).accessibilityIdentifier("results-blank")
                } else {
                    prices(thing, thing.sites.contains(Site.tradera.id) ? found : nil, busy)
                    otherSites(thing)
                    if thing.sites.contains(Site.tradera.id) { traderaState(thing, found, busy) }
                    nothingFound(thing, found, busy)
                    list(thing, found, busy)
                    hiddenOnes(thing)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
    }

    // MARK: The two prices

    private func prices(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        let usual = found?.usual(for: thing), sales = (found?.sold ?? []).count, reading = market.readingSold.contains(thing.id)
        let stale = found != nil && found!.soldMissing && !reading
        let line: String? = usual != nil ? nil : !market.hasKey ? "Needs Tradera's key" : !thing.sites.contains(Site.tradera.id) ? "Tradera is not ticked" : found == nil ? "Shown after a search" : !TraderaAPI.soldWordsFit(found!.askedWords) ? "The search words are too short or too long" : reading ? "Reading the sales…" : stale ? "Could not be fetched" : "Too few sales to say"
        return VStack(alignment: .leading, spacing: 6) {
            (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))) {
                if sales > 0 {
                    Button { desk.sheet = .sold } label: { PriceFigure(name: "Usually sold for", colour: Theme.results, price: usual?.price, line: line, opens: true) }.buttonStyle(.plain).accessibilityHint("Shows the sales").accessibilityIdentifier("tile-usual")
                } else { PriceFigure(name: "Usually sold for", colour: Theme.results, price: usual?.price, line: line).accessibilityIdentifier("tile-usual") }
                PriceFigure(name: "Price when new", colour: Theme.new, price: thing.newPrice, line: thing.newPrice == nil ? "Not typed yet" : nil).accessibilityIdentifier("tile-new")
                Button { desk.sheet = .about } label: { Image(systemName: "info.circle").font(.title3).foregroundStyle(Theme.results).frame(minWidth: 32, minHeight: 32).contentShape(Rectangle().inset(by: -6)) }
                    .buttonStyle(.plain).accessibilityLabel("About price and risk").accessibilityIdentifier("results-about")
            }
            if stale, TraderaAPI.soldWordsFit(found!.askedWords) {
                Spread {
                    Text(usual != nil ? "From \((found!.soldAt ?? found!.at).formatted(.dateTime.day().month(.abbreviated))), no newer ones" : "The sales could not be fetched.").font(.footnote).foregroundStyle(.secondary)
                } second: {
                    Button { market.soldAgain(thing) } label: { Label("Try again", systemImage: "arrow.clockwise") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("sold-again")
                }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: 660, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    // MARK: The other sites

    @ViewBuilder private func otherSites(_ thing: Thing) -> some View {
        let sites = store.data.allSites.filter { !$0.isInApp && thing.sites.contains($0.id) }
        let words = Search.words(thing), any = !sites.isEmpty && !words.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            if any { PartHeading(text: Device.word == "Mac" ? "Click to search there" : "Tap to search there", symbol: "arrow.up.right.square", colour: Theme.services) }
            if any {
                LazyVGrid(columns: big ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 112), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(sites) { site in
                        if let url = site.search(words) {
                            Button { desk.visit(site.id, for: thing.id); openURL(url) } label: { SiteTile(site: site, visited: desk.visited(site.id, for: thing.id)) }
                                .buttonStyle(.plain).accessibilityLabel("Search on \(site.name)").accessibilityValue(desk.visited(site.id, for: thing.id).map(SiteTile.opened) ?? "").accessibilityAddTraits(.isLink).accessibilityIdentifier("open-\(site.id)")
                        }
                    }
                }
            }
            if desk.hintPaste { Text("Saw a good one? Paste it here.").font(.headline).padding(.top, 2).accessibilityIdentifier("hint-paste") }
            Flow(spacing: 8) {
                PasteButton(supportedContentTypes: [.url, .plainText]) { Pasted.read($0) { desk.addFind(store, pasted: $0) } }
                    .labelStyle(.titleAndIcon).buttonBorderShape(.capsule).tint(Theme.item).accessibilityIdentifier("results-paste")
                Button { desk.addFind(store) } label: { Label("Add an ad", systemImage: "plus") }.buttonStyle(SoftButton(colour: Theme.item)).help("Bring an ad from another site into this list").accessibilityIdentifier("find-add")
                if hits.count > 1 { Button { desk.sheet = .compare } label: { Label("Compare", systemImage: "rectangle.split.3x1") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("results-compare") }
            }
        }
    }

    // MARK: How the search stands

    @ViewBuilder private func traderaState(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        if !market.hasKey {
            Notice(symbol: "key.fill", colour: Theme.site("tradera"), title: "See Tradera's ads here", text: "Tradera gives you a free key. With it, ads, sellers and sold prices show in the app.", id: "connect-tradera") {
                Button { desk.sheet = .key } label: { Label("Connect Tradera", systemImage: "key.fill") }.mainButton(Theme.site("tradera")).accessibilityIdentifier("connect-button")
            }
        } else if let problem = market.problem[thing.id] {
            let slate = Color(hex: Paint.slate)
            Notice(symbol: problem.kind == .offline ? "wifi.slash" : problem.kind == .key ? "key.slash.fill" : "exclamationmark.bubble.fill", colour: slate, title: problem.kind == .key ? "The key does not work" : "The search did not work", text: problem.text + (found == nil ? "" : " You see the results from \(found!.at.formatted(date: .abbreviated, time: .shortened))."), id: "search-problem") {
                if problem.kind == .key { Button { desk.sheet = .key } label: { Label("Check the key", systemImage: "key.fill") }.mainButton(Theme.site("tradera")).accessibilityIdentifier("problem-key") }
                else { Button { market.search(thing) } label: { Label("Try again", systemImage: "arrow.clockwise") }.buttonStyle(SoftButton(colour: slate)) }
            }
        } else if busy, found == nil {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Searching Tradera…").foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 24)
        } else if found == nil || !found!.isFor(thing), !Search.words(thing).isEmpty, !busy {
            Notice(symbol: "magnifyingglass", colour: Theme.services, title: found == nil ? "Not searched yet" : "The item has changed", text: found == nil ? "Search Tradera for “\(Search.words(thing))”." : "These results are for “\(found!.askedWords)” as it was before.", id: "search-again") {
                Button { market.search(thing) } label: { Label("Search", systemImage: "magnifyingglass") }.mainButton().accessibilityIdentifier("results-search")
            }
        } else if let found, found.isOld, !busy {
            Notice(symbol: "clock.fill", colour: Color(hex: Paint.slate), title: "Results from \(found.at.formatted(date: .abbreviated, time: .shortened))", text: "Prices and auctions may have changed since.", id: "results-old") {
                Button { market.search(thing) } label: { Label("Search again", systemImage: "magnifyingglass") }.mainButton()
            }
        } else if let found, found.isWidened {
            Text("Searched for “\(found.words)”\(found.from == nil && found.to == nil && (found.askedFrom != nil || found.askedTo != nil) ? ", without price limits" : "").").font(.subheadline).foregroundStyle(.secondary).accessibilityIdentifier("results-widened")
        }
    }

    // MARK: The list

    @ViewBuilder private func list(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        if !hits.isEmpty {
            Spread {
                HStack {
                    PartHeading(text: count(hits.count, "result"), symbol: "list.bullet.rectangle.portrait.fill", colour: Theme.results).accessibilityIdentifier("results-count")
                    if busy { ProgressView().controlSize(.small) }
                }
            } second: {
                Picker("Sort", selection: $order) { ForEach(HitOrder.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.menu).labelsHidden().fixedSize().accessibilityIdentifier("results-sort")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 10, alignment: .top)], alignment: .leading, spacing: 10) {
                ForEach(hits) { hit in HitCard(hit: hit, thingID: thing.id, remove: { removing = $0 }) }
            }
            if let found, thing.sites.contains(Site.tradera.id), found.hasMore(order) {
                Button { market.more(thing) } label: { Label(busy ? "Fetching…" : "Show more from Tradera", systemImage: "arrow.down.circle") }
                    .buttonStyle(SoftButton(colour: Theme.site("tradera"))).disabled(busy).frame(maxWidth: .infinity).accessibilityIdentifier("results-more")
            }
        }
    }

    /// What he hid can come back.
    @ViewBuilder private func hiddenOnes(_ thing: Thing) -> some View {
        if !hidden.isEmpty {
            Button { withAnimation { showHidden.toggle() } } label: { Label(showHidden ? "Close the hidden ads" : "Show \(count(hidden.count, "hidden ad"))", systemImage: showHidden ? "eye.slash" : "eye") }
                .buttonStyle(SoftButton(colour: Theme.new)).frame(maxWidth: .infinity).accessibilityIdentifier("results-hidden")
            if showHidden {
                ForEach(hidden) { h in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 0) { Text(h.title).lineLimit(2); if let p = h.price ?? h.bid { Text(Money.text(p)).font(.subheadline).foregroundStyle(.secondary) } }
                        Spacer(minLength: 8)
                        Button { store.mark(h, of: thing.id) { $0.hidden = false } } label: { Label("Put back", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.results)).fixedSize().accessibilityLabel("Put back \(h.title)").accessibilityIdentifier("unhide-\(h.id)")
                    }
                    .padding(10).background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                }
            }
        }
    }

    /// Nothing on Tradera itself, also when an ad of his own stands in the list.
    @ViewBuilder private func nothingFound(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        if let found, found.isFor(thing), !busy, market.problem[thing.id] == nil, thing.sites.contains(Site.tradera.id), !found.listings.contains(where: { ($0.ends ?? .distantFuture) > Date() }) {
            let limits = found.from != nil || found.to != nil, words = found.words.split(separator: " ").count
            Notice(symbol: "tag.slash.fill", colour: Theme.site("tradera"), title: "No ads on Tradera now", text: "Searched for “\(found.words)”\(limits ? " inside your price limits" : "").", id: "results-none") {
                (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                    if limits { Button { market.search(thing, wider: .noLimits) } label: { Text("Without price limits") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("wider-price") }
                    if words > 1 { Button { market.search(thing, wider: .fewerWords) } label: { Text("Fewer words") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityIdentifier("wider-words") }
                }
            }
        }
    }
}

/// A site to search, with the time he was last there.
private struct SiteTile: View {
    var site: Site
    var visited: Date?
    static func opened(_ d: Date) -> String { "Opened " + (Calendar.current.isDateInToday(d) ? d.formatted(date: .omitted, time: .shortened) : d.formatted(.dateTime.day().month(.abbreviated))) }
    var body: some View {
        HStack(spacing: 6) {
            IconBadge(symbol: Paint.symbol(site: site.id), colour: Theme.site(site.id), size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(site.name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                if let visited { Text(SiteTile.opened(visited)).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(6).frame(maxHeight: .infinity).frame(minHeight: 40)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
    }
}

/// A figure directly under its name.
private struct PriceFigure: View {
    var name: String, colour: Color, price: Int?, line: String?, opens = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme)).lineLimit(1).minimumScaleFactor(0.85)
            HStack(spacing: 5) {
                if let price { Text(Money.text(price)).font(.title3.weight(.bold)).monospacedDigit() }
                if let line { Text(line).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                if opens { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// What he pasted, as text.
enum Pasted {
    static func read(_ items: [NSItemProvider], _ use: @escaping @MainActor (String) -> Void) {
        // Text says more than the link alone: it is taken first.
        for p in items where p.canLoadObject(ofClass: String.self) { _ = p.loadObject(ofClass: String.self) { s, _ in if let s { Task { @MainActor in use(s) } } }; return }
        for p in items where p.canLoadObject(ofClass: URL.self) { _ = p.loadObject(ofClass: URL.self) { u, _ in if let u { Task { @MainActor in use(u.absoluteString) } } }; return }
    }
}

/// The risk of an ad, or what is still missing to say it.
struct HitSign: View {
    var hit: Hit
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if hit.isAsking {
            HStack(spacing: 4) { Image(systemName: "questionmark.circle.fill").font(.body); Text(count(hit.questions.count, "answer") + " missing").font(.subheadline.weight(.semibold)) }
                .foregroundStyle(Theme.ink(Theme.new, scheme)).padding(.horizontal, 8).padding(.vertical, 4).background(Theme.wash(Theme.new, scheme), in: Capsule()).fixedSize()
        } else { RiskSign(level: hit.risk.level) }
    }
}

/// The next question about an ad the app cannot read, answered with one tap.
struct QuestionRow: View {
    var hit: Hit
    @EnvironmentObject private var store: Store
    var body: some View {
        if let q = hit.questions.first, case .find(let id) = hit.source {
            VStack(alignment: .leading, spacing: 6) {
                Text(q.text).font(.subheadline.weight(.semibold))
                Flow(spacing: 6) {
                    ForEach(Array(q.answers.enumerated()), id: \.offset) { i, a in
                        Button { if var f = store.data.find(id) { f.answer(q, i); withAnimation { _ = store.saveFind(f) } } } label: { Text(a).font(.subheadline.weight(.medium)) }
                            .buttonStyle(SoftButton(colour: Theme.new)).accessibilityLabel("\(a), \(hit.title)").accessibilityIdentifier("answer-\(q.rawValue)-\(i)-\(hit.id)")
                    }
                }
            }.accessibilityElement(children: .contain)
        }
    }
}

/// What he said about an ad, in one line: "Asked, 30 Dec · 4 000 kr · note · Task sent 30 Dec".
struct StandLine: View {
    var mark: Mark?
    var isAway = false, hasEnded = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let day = { (d: Date) in d.formatted(.dateTime.day().month(.abbreviated)) }
        let stand = mark?.stands ?? .none
        let parts = [hasEnded ? "No longer for sale" : isAway ? "Not in this search any more" : "",
                     stand == .none ? "" : stand.title + (mark?.standAt.map { ", " + day($0) } ?? ""),
                     mark?.agreed.map { Money.text($0) } ?? "", mark?.note.trimmed ?? "", mark?.taskAt.map { "Task sent \(day($0))" } ?? ""].filter { !$0.isEmpty }
        if !parts.isEmpty {
            Label(parts.joined(separator: " · "), systemImage: stand == .none ? (hasEnded ? "flag.slash.fill" : isAway ? "clock.arrow.circlepath" : mark?.taskAt != nil && mark?.note.trimmed.isEmpty != false ? "checkmark.circle.fill" : "note.text") : stand.symbol)
                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink(Theme.item, scheme)).lineLimit(3)
        }
    }
}

/// Everything he can do with an ad; the same menu on its card and on its page.
struct AdMenu: View {
    var hit: Hit
    var thingID: String
    var open: (Sheet) -> Void
    var hidden: () -> Void = {}
    var remove: ((String) -> Void)?
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var paragon: ParagonDoor
    var body: some View {
        Menu {
            Picker("Where it stands", selection: Binding(get: { store.mark(hit, of: thingID)?.stands ?? .none }, set: { v in store.mark(hit, of: thingID) { $0.stand = v.rawValue } })) {
                ForEach(Stand.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }.pickerStyle(.inline)
            Button { open(.stand(hit)) } label: { Label("Note and price…", systemImage: "note.text") }
            Divider()
            Button { open(.letter(hit)) } label: { Label("Write to the seller…", systemImage: "envelope") }
            Button { open(.pay(hit)) } label: { Label("Before you pay…", systemImage: "creditcard") }
            if paragon.state != .missing { Button { open(.task(hit)) } label: { Label("Task in PARAGON…", systemImage: "checklist") } }
            if case .find(let id) = hit.source { Button { open(.find(id)) } label: { Label("Edit…", systemImage: "pencil") } }
            if let m = store.mark(hit, of: thingID), m.stands == .bought { Button { desk.sell(m, store) } label: { Label("Sell it…", systemImage: "megaphone") } }
            Divider()
            Button { store.hide(hit, of: thingID); hidden() } label: { Label("Not for me", systemImage: "eye.slash") }
            if case .find(let id) = hit.source, let remove { Button { remove(id) } label: { Label("Remove…", systemImage: "trash") } }
        } label: { HStack(spacing: 4) { Text("More"); Image(systemName: "chevron.down").font(.caption.weight(.bold)) } }
        .menuStyle(.button).buttonStyle(SoftButton(colour: Theme.new)).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("More for \(hit.title)").accessibilityIdentifier("hit-more-\(hit.id)")
    }
}
struct KeepButton: View {
    var hit: Hit
    var thingID: String
    @EnvironmentObject private var store: Store
    var body: some View {
        let kept = store.mark(hit, of: thingID)?.kept ?? false
        Button { store.mark(hit, of: thingID) { $0.kept = !kept } } label: { Label(kept ? "Kept" : "Keep", systemImage: kept ? "pin.fill" : "pin") }
            .buttonStyle(SoftButton(colour: Theme.item)).accessibilityLabel(kept ? "Kept: \(hit.title)" : "Keep \(hit.title)").accessibilityIdentifier("hit-keep-\(hit.id)")
    }
}

/// One ad: what, how much, who, how risky and why, and what to do with it.
struct HitCard: View {
    var hit: Hit
    var thingID: String
    var remove: (String) -> Void
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var paragon: ParagonDoor
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize
    private var big: Bool { textSize.isAccessibilitySize }

    private var siteName: String { store.data.site(hit.siteID)?.name ?? "Another site" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Where it is and who sells, with the risk as a coloured sign in the corner.
            Spread {
                HStack(spacing: 6) {
                    IconBadge(symbol: Paint.symbol(site: hit.siteID), colour: Theme.site(hit.siteID), size: 22)
                    Text([siteName, hit.seller].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(big ? 3 : 1)
                }.accessibilityElement(children: .combine)
            } second: {
                if hit.checking { HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Checking…").font(.subheadline).foregroundStyle(.secondary) }.fixedSize() }
                else { Button { desk.sheet = hit.isAsking ? .ad(hit) : .risk(hit) } label: { HitSign(hit: hit) }.buttonStyle(.plain).accessibilityHint(hit.isAsking ? "Opens the ad" : "Shows the reasons").accessibilityIdentifier("hit-sign-\(hit.id)") }
            }
            // A tap on the ad itself opens it inside the app.
            Button { desk.sheet = .ad(hit) } label: {
                HStack(spacing: 6) {
                    (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))) {
                        if let url = hit.picture.flatMap(Web.url) { picture(url) }
                        AdFacts(hit: hit).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle()).accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain).accessibilityHint("Opens the ad in the app").accessibilityIdentifier("hit-ad-\(hit.id)")
            StandLine(mark: hit.mark, isAway: hit.isAway, hasEnded: hit.hasEnded)
            if !hit.has.isEmpty { Label("Has \(hit.has.joined(separator: ", "))", systemImage: "star.fill").font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.pink), scheme)) }
            if let y = hit.olderYear { Label("From \(String(y)), older than you want", systemImage: "calendar").font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.rose), scheme)) }
            if hit.isAsking { QuestionRow(hit: hit) }
            else if !hit.checking {
                Button { desk.sheet = .risk(hit) } label: {
                    HStack(spacing: 5) {
                        Text(hit.risk.reasons.joined(separator: ". ") + ".").font(.subheadline).lineLimit(big ? 4 : 1).truncationMode(.tail)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle().inset(by: -4))
                }
                .buttonStyle(.plain).accessibilityIdentifier("hit-risk-\(hit.id)")
            }
            if big { Flow(spacing: 8) { buttons(wide: false) } }
            else { ViewThatFits(in: .horizontal) { HStack(spacing: 8) { buttons(wide: true) }; HStack(spacing: 8) { buttons(wide: false) }; Flow(spacing: 8) { buttons(wide: false) } }.frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .accessibilityElement(children: .contain).accessibilityIdentifier("hit-\(hit.id)")
    }

    @ViewBuilder private func buttons(wide: Bool) -> some View {
        if let url = Web.url(hit.link) {
            Link(destination: url) { Label("See the ad", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityLabel("See the ad \(hit.title)").accessibilityIdentifier("hit-open-\(hit.id)")
        }
        KeepButton(hit: hit, thingID: thingID)
        if wide, paragon.state != .missing {
            Button { desk.sheet = .task(hit) } label: { Label("Task", systemImage: "checklist") }.buttonStyle(SoftButton(colour: Theme.paragon)).accessibilityLabel("Task for \(hit.title)").accessibilityIdentifier("hit-task-\(hit.id)")
        }
        if wide, case .find(let id) = hit.source {
            Button { desk.sheet = .find(id) } label: { Label("Edit", systemImage: "pencil") }.buttonStyle(SoftButton(colour: Theme.item)).accessibilityLabel("Edit \(hit.title)").accessibilityIdentifier("hit-edit-\(hit.id)")
        }
        AdMenu(hit: hit, thingID: thingID, open: { desk.sheet = $0 }, remove: remove)
    }

    private func picture(_ url: URL) -> some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image { image.resizable().scaledToFill() } else { Theme.wash(Theme.site(hit.siteID), scheme) }
        }
        .frame(width: 76, height: 76).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).accessibilityHidden(true)
    }
}

/// Title, price and what goes with it: on the card and on the ad's page.
struct AdFacts: View {
    var hit: Hit
    var whole = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(hit.title).font(whole ? .title3.weight(.bold) : .headline).lineLimit(whole ? nil : 2).multilineTextAlignment(.leading)
            if let p = hit.price {
                ViewThatFits(in: .horizontal) { HStack(spacing: 8) { price(p); compared; news }; VStack(alignment: .leading, spacing: 2) { price(p); HStack(spacing: 8) { compared; news } }; VStack(alignment: .leading, spacing: 2) { price(p); compared; news } }
            }
            if let c = hit.cost { Text(c.line).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
            else if case .find = hit.source, hit.price != nil, !hit.isAsking { Text("Freight and fee not known").font(.subheadline).foregroundStyle(.secondary) }
            if let b = hit.bid { Text(hit.bids > 0 ? "Bid now \(Money.text(b)), \(count(hit.bids, "bid"))" : "First bid \(Money.text(b))").font(hit.price == nil ? .title3.weight(.bold) : .subheadline) }
            if hit.price == nil, hit.isNew { NewSign() }
            if hit.bid != nil, let m = hit.bidMost, !whole || (hit.bid ?? 0) > m {
                // Over his limit already: said plainly, without the risk's colours.
                Text((hit.bid ?? 0) > m ? "Over your highest bid, \(Money.text(m))" : "Bid at most \(Money.text(m))").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink(Theme.results, scheme))
            }
            if hit.bid != nil, let e = hit.ends { Text("Ends \(e.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))").font(.subheadline).foregroundStyle(.secondary) }
        }
    }
    private func price(_ p: Int) -> some View { Text(Money.text(p)).font(whole ? .title2.weight(.bold) : .title3.weight(.bold)).monospacedDigit() }
    @ViewBuilder private var news: some View {
        if hit.isNew { NewSign() }
        if let w = hit.was { Text("was \(Money.text(w))").font(.subheadline).foregroundStyle(.secondary).fixedSize() }
    }
    @ViewBuilder private var compared: some View {
        if let c = hit.compared { Text(c).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink(Theme.results, scheme)).padding(.horizontal, 7).padding(.vertical, 2).background(Theme.wash(Theme.results, scheme), in: Capsule()).fixedSize() }
    }
}
