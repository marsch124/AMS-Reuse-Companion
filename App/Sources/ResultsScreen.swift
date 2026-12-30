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
    @State private var hits: [Hit] = []
    @State private var removing: String?
    /// Goes up when an auction in the list has ended, so it leaves by itself.
    @State private var clock = 0
    @Environment(\.openURL) private var openURL

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    private var isPhone: Bool { width == .compact }
    #endif

    private struct Input: Equatable { var thing: Thing; var finds: [Find]; var found: Found?; var order: HitOrder; var readingSold: Bool; var readingRatings: Bool; var sites: [Site]; var clock: Int }

    var body: some View {
        let thing = desk.thing(store), found = market.hasKey ? market.found[thing.id] : nil, busy = market.busy.contains(thing.id)
        let input = Input(thing: thing, finds: store.data.finds(of: thing.id), found: thing.sites.contains(Site.tradera.id) ? found : nil, order: order, readingSold: market.readingSold.contains(thing.id), readingRatings: (market.readingRatings[thing.id] ?? 0) > 0, sites: store.data.sites, clock: clock)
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
            let new = Results.hits(thing: i.thing, finds: i.finds, listings: i.found?.listings ?? [], ratings: i.found?.ratings ?? [:], usual: i.found?.usual, sites: ReuseData(sites: i.sites), order: i.order, readingSold: i.readingSold, readingRatings: i.readingRatings)
            // The risks arrive in groups: the list stays still until the last one is in, then it is sorted once.
            let reading = i.readingSold || i.readingRatings
            if reading, old.order == i.order, old.thing.id == i.thing.id, !hits.isEmpty { hits = Results.held(new, as: hits.map(\.id)) }
            else if old.readingRatings || old.readingSold { withAnimation { hits = new } }
            else { hits = new }
        }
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
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
    }

    // MARK: The two prices

    private func prices(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        let usual = found?.usual, sales = (found?.sold ?? []).filter(Usual.counts).count, reading = market.readingSold.contains(thing.id)
        let stale = found != nil && found!.soldMissing && !reading
        let line: String? = usual != nil ? nil : !market.hasKey ? "Needs Tradera's key" : !thing.sites.contains(Site.tradera.id) ? "Tradera is not ticked" : found == nil ? "Shown after a search" : !TraderaAPI.soldWordsFit(found!.askedWords) ? "The search words are too short or too long" : reading ? "Reading the sales…" : stale ? "Could not be fetched" : "Too few sales to say"
        return VStack(alignment: .leading, spacing: 6) {
            (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))) {
                if sales > 0 {
                    Button { desk.sheet = .sold } label: { PriceFigure(name: "Usually sold for", colour: Theme.results, price: usual?.price, line: line, opens: true) }.buttonStyle(.plain).accessibilityHint("Shows the \(count(sales, "sale"))").accessibilityIdentifier("tile-usual")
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
            Spread {
                if any { PartHeading(text: Device.word == "Mac" ? "Click to search there" : "Tap to search there", symbol: "arrow.up.right.square", colour: Theme.services) }
            } second: {
                Button { desk.addFind(store) } label: { Label("Add an ad", systemImage: "plus") }.buttonStyle(SoftButton(colour: Theme.item)).help("Bring an ad from another site into this list").accessibilityIdentifier("find-add")
            }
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
                ForEach(hits) { hit in HitCard(hit: hit, remove: { removing = $0 }) }
            }
            if let found, thing.sites.contains(Site.tradera.id), found.hasMore(order) {
                Button { market.more(thing) } label: { Label(busy ? "Fetching…" : "Show more from Tradera", systemImage: "arrow.down.circle") }
                    .buttonStyle(SoftButton(colour: Theme.site("tradera"))).disabled(busy).frame(maxWidth: .infinity).accessibilityIdentifier("results-more")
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

/// One ad: what, how much, who, how risky and why, and what to do with it.
struct HitCard: View {
    var hit: Hit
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
                else { Button { desk.sheet = .risk(hit) } label: { RiskSign(level: hit.risk.level) }.buttonStyle(.plain).accessibilityHint("Shows the reasons").accessibilityIdentifier("hit-sign-\(hit.id)") }
            }
            (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))) {
                if let url = hit.picture.flatMap(Web.url) { picture(url) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.title).font(.headline).lineLimit(2)
                    if let p = hit.price { ViewThatFits(in: .horizontal) { HStack(spacing: 8) { price(p); comparedText }; VStack(alignment: .leading, spacing: 2) { price(p); comparedText } } }
                    if let b = hit.bid { Text(hit.bids > 0 ? "Bid now \(Money.text(b)), \(count(hit.bids, "bid"))" : "First bid \(Money.text(b))").font(hit.price == nil ? .title3.weight(.bold) : .subheadline) }
                    if hit.bid != nil, let e = hit.ends { Text("Ends \(e.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))").font(.subheadline).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            }
            if !hit.has.isEmpty { Label("Has \(hit.has.joined(separator: ", "))", systemImage: "star.fill").font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.pink), scheme)) }
            if let y = hit.olderYear { Label("From \(String(y)), older than you want", systemImage: "calendar").font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.rose), scheme)) }
            if !hit.checking {
                Button { desk.sheet = .risk(hit) } label: {
                    HStack(spacing: 5) {
                        Text(hit.risk.reasons.joined(separator: ". ") + ".").font(.subheadline).lineLimit(big ? 4 : 1).truncationMode(.tail)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle().inset(by: -4))
                }
                .buttonStyle(.plain).accessibilityIdentifier("hit-risk-\(hit.id)")
            }
            (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                if let url = Web.url(hit.link) {
                    Link(destination: url) { Label("See the ad", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.results)).accessibilityLabel("See the ad \(hit.title)").accessibilityIdentifier("hit-open-\(hit.id)")
                }
                if paragon.state != .missing {
                    let done = paragon.sent.contains(hit.id)
                    Button { desk.sheet = .task(hit) } label: { Label(done ? "Task sent" : "Task", systemImage: done ? "checkmark.circle.fill" : "checklist") }
                        .buttonStyle(SoftButton(colour: Theme.paragon)).accessibilityLabel(done ? "Task sent for \(hit.title)" : "Task for \(hit.title)").accessibilityIdentifier("hit-task-\(hit.id)")
                }
                if case .find(let id) = hit.source {
                    Button { desk.sheet = .find(id) } label: { Label("Edit", systemImage: "pencil") }.buttonStyle(SoftButton(colour: Theme.item)).accessibilityLabel("Edit \(hit.title)").accessibilityIdentifier("hit-edit-\(hit.id)")
                }
            }
            .lineLimit(1)
        }
        .padding(10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .contextMenu { if case .find(let id) = hit.source { Button { remove(id) } label: { Label("Remove…", systemImage: "trash") } } }
        .accessibilityElement(children: .contain).accessibilityIdentifier("hit-\(hit.id)")
    }

    private func price(_ p: Int) -> some View { Text(Money.text(p)).font(.title3.weight(.bold)).monospacedDigit() }
    @ViewBuilder private var comparedText: some View {
        if let c = hit.compared { Text(c).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink(Theme.results, scheme)).padding(.horizontal, 7).padding(.vertical, 2).background(Theme.wash(Theme.results, scheme), in: Capsule()).fixedSize() }
    }

    private func picture(_ url: URL) -> some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image { image.resizable().scaledToFill() } else { Theme.wash(Theme.site(hit.siteID), scheme) }
        }
        .frame(width: 76, height: 76).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).accessibilityHidden(true)
    }
}
