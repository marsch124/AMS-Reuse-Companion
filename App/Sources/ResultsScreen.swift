import SwiftUI
import ReuseCore

/// What was found: the two prices to judge by, the other sites to open, and one list of ads.
struct ResultsScreen: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @Environment(\.dynamicTypeSize) private var textSize
    private var big: Bool { textSize.isAccessibilitySize }
    @AppStorage("sortOrder") private var order = HitOrder.risk
    @State private var hits: [Hit] = []
    @State private var removing: String?

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    private var isPhone: Bool { width == .compact }
    #endif

    private struct Input: Equatable { var thing: Thing; var finds: [Find]; var found: Found?; var order: HitOrder; var readingSold: Bool; var readingRatings: Bool }

    var body: some View {
        let thing = desk.thing(store), found = market.hasKey ? market.found[thing.id] : nil, busy = market.busy.contains(thing.id)
        let input = Input(thing: thing, finds: store.data.finds(of: thing.id), found: thing.sites.contains(Site.tradera.id) ? found : nil, order: order, readingSold: market.readingSold.contains(thing.id), readingRatings: (market.readingRatings[thing.id] ?? 0) > 0)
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
        .onChange(of: input, initial: true) { _, i in
            hits = Results.hits(thing: i.thing, finds: i.finds, listings: i.found?.listings ?? [], ratings: i.found?.ratings ?? [:], usual: i.found?.usual, order: i.order, readingSold: i.readingSold, readingRatings: i.readingRatings)
        }
        .confirmationDialog("Remove this find?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { id in
            Button("Remove", role: .destructive) { _ = store.removeFind(id) }
            Button("Cancel", role: .cancel) {}
        }
        .screenID("results-screen")
    }

    private func content(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if thing.isBlank {
                    ContentUnavailableView("Nothing to look for yet", systemImage: "magnifyingglass", description: Text("Describe an item or type its model, then press Search."))
                        .padding(.top, 60).accessibilityIdentifier("results-blank")
                } else {
                    prices(thing, found, busy)
                    otherSites(thing)
                    if thing.sites.contains(Site.tradera.id) { traderaState(thing, found, busy) }
                    list(thing, found, busy)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
    }

    // MARK: The two prices

    @ViewBuilder private func prices(_ thing: Thing, _ found: Found?, _ busy: Bool) -> some View {
        let usual = found?.usual, sales = (found?.sold ?? []).filter(Usual.counts).count
        let sold = PriceTile(name: "Usually sold for", symbol: "chart.bar.fill", colour: Theme.results, price: usual?.price,
                             line: usual != nil ? nil : !market.hasKey ? "Needs Tradera's key" : found == nil ? "Shown after a search" : !TraderaAPI.soldWordsFit(found!.words) ? "The search words are too short or too long" : market.readingSold.contains(thing.id) ? "Reading the sales…" : found!.soldMissing ? "Could not be fetched" : "Too few sales to say",
                             link: sales == 0 ? nil : sales == 1 ? "See the sale" : "See the \(sales) sales")
        (big ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))) {
            if sales > 0 { Button { desk.sheet = .sold } label: { sold }.buttonStyle(.plain).accessibilityIdentifier("tile-usual") }
            else { sold.accessibilityIdentifier("tile-usual") }
            PriceTile(name: "Price when new", symbol: "shippingbox.fill", colour: Theme.new, price: thing.newPrice, line: thing.newPrice == nil ? "Type it under Item" : nil, link: nil).accessibilityIdentifier("tile-new")
        }
        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 660, alignment: .leading)
    }

    // MARK: The other sites

    @ViewBuilder private func otherSites(_ thing: Thing) -> some View {
        let sites = store.data.allSites.filter { !$0.isInApp && thing.sites.contains($0.id) }
        let words = Search.words(thing)
        VStack(alignment: .leading, spacing: 6) {
            Spread {
                PartHeading(text: "Other sites", symbol: "globe", colour: Theme.services)
            } second: {
                Button { desk.addFind(store) } label: { Label("Add a find", systemImage: "plus") }.buttonStyle(SoftButton(colour: Theme.item)).help("Bring an ad from another site into this list").accessibilityIdentifier("find-add")
            }
            if !sites.isEmpty, !words.isEmpty {
                LazyVGrid(columns: big ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(sites) { site in
                        if let url = site.search(words) {
                            Link(destination: url) {
                                HStack(spacing: 8) {
                                    IconBadge(symbol: Paint.symbol(site: site.id), colour: Theme.site(site.id), size: 30)
                                    Text(site.name).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.85)
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right.square").font(.subheadline).foregroundStyle(.secondary)
                                }
                                .padding(8).background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel("Search on \(site.name)").accessibilityIdentifier("open-\(site.id)")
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
                Button { desk.sheet = .key } label: { Label("Connect Tradera", systemImage: "key.fill") }.buttonStyle(.borderedProminent).tint(Theme.site("tradera")).accessibilityIdentifier("connect-button")
            }
        } else if let problem = market.problem[thing.id] {
            Notice(symbol: "wifi.exclamationmark", colour: Color(hex: Paint.orange), title: "The search did not work", text: problem + (found == nil ? "" : " You see the results from \(found!.at.formatted(date: .abbreviated, time: .shortened))."), id: "search-problem") {
                Button { market.search(thing) } label: { Label("Try again", systemImage: "arrow.clockwise") }.buttonStyle(SoftButton(colour: Color(hex: Paint.orange)))
            }
        } else if busy, found == nil {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Searching Tradera…").foregroundStyle(.secondary) }.frame(maxWidth: .infinity).padding(.vertical, 24)
        } else if found == nil || !found!.isFor(thing), !Search.words(thing).isEmpty, !busy {
            Notice(symbol: "magnifyingglass", colour: Theme.services, title: found == nil ? "Not searched yet" : "The item has changed", text: found == nil ? "Search Tradera for “\(Search.words(thing))”." : "These results are for “\(found!.words)” as it was before.", id: "search-again") {
                Button { market.search(thing) } label: { Label("Search", systemImage: "magnifyingglass") }.buttonStyle(.borderedProminent).accessibilityIdentifier("results-search")
            }
        } else if let found, found.isOld, !busy {
            Notice(symbol: "clock.fill", colour: Color(hex: Paint.slate), title: "Results from \(found.at.formatted(date: .abbreviated, time: .shortened))", text: "Prices and auctions may have changed since.", id: "results-old") {
                Button { market.search(thing) } label: { Label("Search again", systemImage: "magnifyingglass") }.buttonStyle(.borderedProminent)
            }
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
            if let found, thing.sites.contains(Site.tradera.id), found.page < found.pages {
                Button { market.more(thing) } label: { Label(busy ? "Fetching…" : "Show more from Tradera", systemImage: "arrow.down.circle") }
                    .buttonStyle(SoftButton(colour: Theme.site("tradera"))).disabled(busy).frame(maxWidth: .infinity).accessibilityIdentifier("results-more")
            }
        } else if found != nil, !busy, market.problem[thing.id] == nil, thing.sites.contains(Site.tradera.id) {
            ContentUnavailableView("No ads on Tradera now", systemImage: "tag.slash", description: Text("Try fewer words or a wider price, or look on the other sites.")).accessibilityIdentifier("results-none")
        }
    }
}

/// A figure directly under its name.
private struct PriceTile: View {
    var name: String, symbol: String, colour: Color, price: Int?, line: String?, link: String?
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                IconBadge(symbol: symbol, colour: colour, size: 30)
                Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme)).fixedSize(horizontal: false, vertical: true)
            }
            if let price { Text(Money.text(price)).font(.title2.weight(.bold)).monospacedDigit() }
            if let line { Text(line).font(.footnote).foregroundStyle(.secondary) }
            if let link { Label(link, systemImage: "list.bullet").font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink(colour, scheme)) }
        }
        .padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.wash(colour, scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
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
        VStack(alignment: .leading, spacing: 8) {
            (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))) {
                picture
                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.title).font(.headline).lineLimit(2)
                    if let p = hit.price {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) { price(p); comparedText }
                            VStack(alignment: .leading, spacing: 0) { price(p); comparedText }
                        }
                    }
                    if let b = hit.bid { Text(hit.bids > 0 ? "Bid now \(Money.text(b)), \(count(hit.bids, "bid"))" : "First bid \(Money.text(b))").font(hit.price == nil ? .title3.weight(.bold) : .subheadline) }
                    if hit.bid != nil, let e = hit.ends { Text("Ends \(e.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))").font(.subheadline).foregroundStyle(.secondary) }
                    Text([siteName, hit.seller].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            }
            if !hit.has.isEmpty { Label("Has \(hit.has.joined(separator: ", "))", systemImage: "star.fill").font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.pink), scheme)) }
            if let y = hit.olderYear { Label("From \(String(y)), older than you want", systemImage: "calendar").font(.subheadline).foregroundStyle(Theme.ink(Color(hex: Paint.orange), scheme)) }
            if hit.checking { checking } else { risk }
            (big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))) {
                if let url = Web.url(hit.link) {
                    Link(destination: url) { Label("Open", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: Theme.site(hit.siteID))).accessibilityLabel("Open \(hit.title)").accessibilityIdentifier("hit-open-\(hit.id)")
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
        .contextMenu { if case .find(let id) = hit.source { Button(role: .destructive) { remove(id) } label: { Label("Remove…", systemImage: "trash") } } }
        .accessibilityElement(children: .contain).accessibilityIdentifier("hit-\(hit.id)")
    }

    private func price(_ p: Int) -> some View { Text(Money.text(p)).font(.title3.weight(.bold)).monospacedDigit() }
    @ViewBuilder private var comparedText: some View { if let c = hit.compared { Text(c).font(.subheadline).foregroundStyle(.secondary) } }

    private var picture: some View {
        AsyncImage(url: hit.picture.flatMap(Web.url)) { phase in
            if let image = phase.image { image.resizable().scaledToFill() }
            else { Theme.wash(Theme.site(hit.siteID), scheme).overlay { Image(systemName: Paint.symbol(site: hit.siteID)).font(.system(size: 30)).foregroundStyle(Theme.ink(Theme.site(hit.siteID), scheme)) } }
        }
        .frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)).accessibilityHidden(true)
    }

    private var checking: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Checking the risk…").font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(8).background(Theme.wash(Color(hex: Paint.slate), scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
    }
    private var risk: some View {
        let colour = Theme.risk(hit.risk.level)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: Theme.riskSymbol(hit.risk.level)).font(.title3).foregroundStyle(Theme.ink(colour, scheme))
            VStack(alignment: .leading, spacing: 0) {
                Text(hit.risk.level.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme))
                Text(hit.risk.reasons.joined(separator: ". ") + ".").font(.subheadline).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(8).background(Theme.wash(colour, scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine).accessibilityIdentifier("hit-risk-\(hit.id)")
    }
}
