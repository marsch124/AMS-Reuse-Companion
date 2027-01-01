import SwiftUI
import ReuseCore

/// Everything he is looking for: best price, number of ads, last search, and what is new.
struct MyListSheet: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var removing: Thing?
    @State private var lines: [String: Line] = [:]
    @State private var typed = ""
    @FocusState private var searchFocused: Bool
    /// The cursor is put into the search once, when the list opens: not again when the row scrolls back.
    @State private var cursorGiven = false

    private struct Line: Equatable { var best: Int?; var ads: Int; var at: Date? }
    private struct Input: Equatable { var thing: Thing; var finds: [Find]; var marks: [String: Mark]; var at: Date?; var count = 0 }
    private func inputs(_ things: [Thing]) -> [String: Input] {
        Dictionary(uniqueKeysWithValues: things.map { t in
            let f = market.found[t.id]
            return (t.id, Input(thing: t, finds: store.data.finds(of: t.id), marks: store.data.marks(of: t.id), at: f?.at, count: (f?.listings.count ?? 0) + (f?.details?.count ?? 0)))
        })
    }

    var body: some View {
        let things = store.data.liveThings, now = desk.thing(store).id
        let searched = things.filter { $0.sites.contains(Site.tradera.id) && !Search.words($0).isEmpty }
        NavigationStack {
            List {
                if things.isEmpty {
                    ContentUnavailableView("Nothing on your list yet", systemImage: "tray", description: Text("Tap New and say what you want."))
                } else {
                    if market.hasKey, !searched.isEmpty {
                        Section {
                            Button { market.checkAll(things) } label: {
                                HStack(spacing: 8) {
                                    if market.checking != nil { ProgressView().controlSize(.small).tint(.white) } else { Image(systemName: "arrow.clockwise") }
                                    Text(market.checking != nil ? "Checking \(min(market.checked.count + 1, searched.count)) of \(searched.count)…" : "Check all")
                                }.foregroundStyle(.white).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 3)
                            }
                            .mainButton().buttonBorderShape(.capsule).allowsHitTesting(market.checking == nil).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).accessibilityIdentifier("list-check")
                        }
                    }
                    // With many items: search on top, ready to type in.
                    let shown = shownThings(things)
                    if things.count > 12 {
                        Section {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                                TextField("Search by name", text: $typed, prompt: Text("Search by name")).textFieldStyle(.seen).labelsHidden().autocorrectionDisabled()
                                    .focused($searchFocused).onSubmit { if !typed.trimmed.isEmpty, let first = shown.first { desk.pick(first.id); dismiss() } }
                                    .accessibilityIdentifier("list-search")
                                    .onAppear { if !cursorGiven { cursorGiven = true; searchFocused = true } }
                            }
                            .tightRow()
                        }
                    }
                    Section {
                        ForEach(shown) { t in row(t, isNow: t.id == now) }
                        if shown.isEmpty { Text("Nothing has \u{201C}\(typed.trimmed)\u{201D} in it.").foregroundStyle(.secondary).accessibilityIdentifier("list-none") }
                    }
                }
            }
            .tightPage().navigationTitle("My list").inlineTitle()
            .toolbar {
                ToolbarItem(placement: .primaryAction) { Button { dismiss(); desk.newThing(store) } label: { HStack(spacing: 4) { Image(systemName: "plus"); Text("New") }.accessibilityElement(children: .combine) }.accessibilityIdentifier("list-new") }
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("list-done") }
            }
        }
        .overlay(alignment: .bottom) { UndoBar().padding(.bottom, 14) }
        .macSheet().screenID("list-sheet")
        .onAppear { things.forEach { market.recall($0.id) } }
        // Only the lines of items that changed are made again.
        .onChange(of: inputs(things), initial: true) { old, new in
            for t in things where lines[t.id] == nil || old[t.id] != new[t.id] { lines[t.id] = line(t) }
        }
        .confirmationDialog("Remove “\(removing?.title ?? "")”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { t in
            Button("Remove", role: .destructive) { desk.remove(store, market, t.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("It and the ads you added to it go away on all your devices. Settings can put them back.") }
    }

    private func shownThings(_ things: [Thing]) -> [Thing] {
        guard things.count > 12 else { return things }
        let byID = Dictionary(things.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return PickSearch.hits(typed, in: things.map { PickItem(id: $0.id, name: $0.title) }).compactMap { byID[$0.id] }
    }

    private func line(_ t: Thing) -> Line {
        let f = t.sites.contains(Site.tradera.id) && market.hasKey ? market.found[t.id] : nil
        let hits = Results.hits(thing: t, finds: store.data.finds(of: t.id), listings: f?.listings ?? [], ratings: [:], usual: nil, sites: store.data, marks: store.data.marks(of: t.id), details: f?.details ?? [:], order: .price)
            .filter { !$0.hasEnded && $0.stand != .gone }
        return Line(best: hits.filter { $0.fault == nil && !$0.isAway }.compactMap(\.price).min(), ads: hits.count, at: f?.at)
    }
    private func day(_ d: Date) -> String { Calendar.current.isDateInToday(d) ? d.formatted(date: .omitted, time: .shortened) : d.formatted(.dateTime.day().month(.abbreviated)) }

    private func row(_ t: Thing, isNow: Bool) -> some View {
        let l = lines[t.id], news = market.hasKey && t.sites.contains(Site.tradera.id) ? market.found[t.id]?.news : nil, problem = market.problem[t.id]
        return HStack(spacing: 8) {
            Button { desk.pick(t.id); dismiss() } label: {
                HStack(spacing: 10) {
                    Image(systemName: isNow ? "largecircle.fill.circle" : "circle").foregroundStyle(isNow ? AnyShapeStyle(Theme.ink(Theme.item, scheme)) : AnyShapeStyle(.tertiary)).accessibilityLabel(isNow ? "Open now" : "")
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).font(.headline).lineLimit(2)
                        if let l {
                            Text([l.best.map { "From \(Money.text($0))" } ?? "", l.ads > 0 ? count(l.ads, "ad") : l.at != nil ? "No ads" : "", l.at.map { "searched \(day($0))" } ?? "Not searched yet"].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        if market.checking == nil, let problem, market.checked.isEmpty == false || problem.kind == .key { Text(problem.kind == .key ? "The key does not work" : "Could not be checked").font(.footnote).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                    if market.checking == t.id { ProgressView().controlSize(.small) }
                    else if let news, news.new > 0 || news.cheaper > 0 {
                        VStack(alignment: .trailing, spacing: 3) {
                            if news.new > 0 { NewSign(text: "\(news.new) new") }
                            if news.cheaper > 0 { Text("\(news.cheaper) cheaper").font(.footnote).foregroundStyle(.secondary) }
                        }
                    } else if news != nil, market.checked.contains(t.id) { Text("None new").font(.footnote).foregroundStyle(.secondary) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(isNow ? .isSelected : []).accessibilityIdentifier("list-item-\(t.id)")
            Button { removing = t } label: { Image(systemName: "trash").foregroundStyle(Theme.ink(Theme.new, scheme)).frame(minWidth: 32, minHeight: 32).contentShape(Rectangle().inset(by: -6)) }
                .buttonStyle(.plain).accessibilityLabel("Remove \(t.title)").accessibilityIdentifier("list-remove-\(t.id)")
        }
        .tightRow()
    }
}

/// "New": solid blue, so it is not taken for a price note.
struct NewSign: View {
    var text = "New"
    var body: some View { Text(text).font(.footnote.weight(.bold)).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2).background(Theme.results, in: Capsule()).fixedSize() }
}

/// What was removed, newest first, each with Put back.
struct RemovedScreen: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        let removed = store.data.removals
        Form {
            if removed.isEmpty { Text("Nothing was removed.").foregroundStyle(.secondary) }
            ForEach(removed.prefix(200)) { r in
                HStack(spacing: 10) {
                    IconBadge(symbol: look(r).0, colour: look(r).1, size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.title).lineLimit(2)
                        Text([r.things > 0 && r.finds > 0 ? "with \(count(r.finds, "ad"))" : r.sales > 0 && r.buyers + r.photos > 0 ? "with \(count(r.buyers, "buyer")) and \(count(r.photos, "photo"))" : "", r.at.formatted(.dateTime.day().month(.abbreviated).hour().minute())].filter { !$0.isEmpty }.joined(separator: ", ")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button { _ = store.putBack(r.at) } label: { Label("Put back", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton(colour: Theme.results)).fixedSize().accessibilityLabel("Put back \(r.title)").accessibilityIdentifier("put-back")
                }.tightRow()
            }
        }
        .formStyle(.grouped).navigationTitle("Removed").inlineTitle().screenID("removed-screen")
    }
    private func look(_ r: Removal) -> (String, Color) {
        r.things > 0 ? ("tag.fill", Theme.item) : r.sales > 0 ? ("megaphone.fill", Theme.sell) : r.sites > 0 ? ("globe", Theme.services) : r.finds > 0 ? ("doc.text.fill", Theme.new) : r.photos > 0 ? ("photo.fill", Theme.services) : ("person.fill", Theme.new)
    }
}
