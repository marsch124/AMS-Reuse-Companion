import SwiftUI
import UniformTypeIdentifiers
import ReuseCore

/// A page with Cancel and Save, the same everywhere: Escape cancels, Save stands at the right.
struct SavePage<Content: View>: View {
    var title: String
    var save = "Save"
    var id: String
    var canSave = true
    /// Something was typed: a swipe does not close the page, only Cancel does.
    var changed = false
    var cancelled: () -> Void = {}
    /// True closes the page.
    var action: () -> Bool
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form { content }.formStyle(.grouped).tightPage().navigationTitle(title).inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { cancelled(); dismiss() }.accessibilityIdentifier("\(id)-cancel") }
                    ToolbarItem(placement: .confirmationAction) { Button { if canSave, action() { dismiss() } } label: { Text(save).foregroundStyle(.white) }.mainButton(ready: canSave).accessibilityIdentifier("\(id)-save") }
                }
        }
        .interactiveDismissDisabled(changed).macSheet().notSavedAlert().screenID("\(id)-sheet")
    }
}

/// An ad from a site the app cannot search: paste its link, say what the ad says about the seller.
struct FindSheet: View {
    var findID: String?
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var find = Find(thingID: "")
    @State private var start = Find(thingID: "")
    @State private var loaded = false
    /// He chose the site himself: a new address does not change it.
    @State private var sitePicked = false
    /// The link as it stood when the page opened: it changes no site.
    @State private var opened = ""
    @State private var askRemove = false
    @State private var pasteNote: String?
    private var key: String { findID ?? "new-" + start.thingID }

    var body: some View {
        SavePage(title: findID == nil ? "Add an ad" : "Edit the ad", id: "find", canSave: !find.title.trimmed.isEmpty || !find.link.trimmed.isEmpty, changed: find != start, cancelled: { store.keepTyped(key, nil) }, action: save) {
            Section {
                Spread { Text("Copy the ad's link, then paste it here.").font(.subheadline).foregroundStyle(.secondary) }
                    second: { PasteButton(supportedContentTypes: [.url, .plainText], payloadAction: paste).buttonBorderShape(.capsule) }.tightRow()
                if let pasteNote { Text(pasteNote).font(.footnote).foregroundStyle(.secondary) }
                Field(name: "Link", symbol: "link", colour: Theme.services) {
                    TextField("Link", text: $find.link, prompt: Text("https://")).addressPad().accessibilityIdentifier("find-link")
                }
                Field(name: "Title", symbol: "text.quote", colour: Theme.item) {
                    TextField("Title", text: $find.title, prompt: Text("What the ad is called")).accessibilityIdentifier("find-title")
                }
                Field(name: "Price", symbol: "banknote.fill", colour: Theme.results) {
                    HStack { NumberField(name: "Price", prompt: "Not known", value: $find.price).accessibilityIdentifier("find-price"); Text("kr").foregroundStyle(.secondary) }
                }
                Field(name: "Site", symbol: Paint.symbol(site: find.site), colour: Theme.site(find.site)) {
                    Picker("Site", selection: Binding(get: { find.site }, set: { find.site = $0; sitePicked = true })) {
                        ForEach(store.data.allSites) { Text($0.name).tag($0.id) }
                        if store.data.site(find.site) == nil { Text("Another site").tag(find.site) }
                    }
                    .tint(.primary)
                    #if os(iOS)
                    .padding(.leading, -12).padding(.vertical, -7)
                    #else
                    .padding(.leading, -12)
                    #endif
                    .accessibilityIdentifier("find-site")
                }
            }
            Section {
                Picker(selection: $find.seller) { ForEach(SellerKind.allCases) { Text($0.title).tag($0.rawValue) } } label: { said("person.fill", Paint.brown, "Seller") }.tightRow().accessibilityIdentifier("find-seller")
                Toggle(isOn: $find.wantsPaymentFirst) { said("creditcard.fill", Paint.navy, "Wants payment first") }.tint(Color(hex: Paint.slate)).tightRow().accessibilityIdentifier("find-payment")
                Toggle(isOn: $find.canMeet) { said("person.2.wave.2.fill", Paint.pink, "You can meet and test it") }.tint(Color(hex: Paint.slate)).tightRow().accessibilityIdentifier("find-meet")
            } header: { PartHeading(text: "What the ad says", symbol: "text.magnifyingglass", colour: Color(hex: Paint.slate)) } footer: { Text("This decides the risk.") }
            if findID != nil {
                Section { RemoveButton(text: "Remove this ad") { askRemove = true }.accessibilityIdentifier("find-remove") }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            start = findID.flatMap { store.data.find($0) } ?? Find(thingID: desk.thing(store).id)
            find = start
            // The app was closed while he looked at the ad: what he had typed is here again.
            // Only when no other device has changed the ad since.
            if let typed = store.typed(key), typed.thingID == start.thingID, findID == nil || typed.meta == start.meta {
                find = typed
                pasteNote = "What you typed before is still here."
            }
            opened = find.link
        }
        .onChange(of: find.link) { old, new in
            // A whole ad pasted into the link field is taken apart.
            if new.contains(where: \.isWhitespace) {
                let r = AdText.read(new)
                find.link = old
                take(r)
            } else if old != new, loaded, !sitePicked, new != opened, let to = Web.url(new), opened.isEmpty || to.host() != Web.url(opened)?.host() { find.site = store.data.site(ofLink: new)?.id ?? Site.other }
        }
        .onChange(of: find) { if loaded { store.keepTyped(key, find == start ? nil : find) } }
        .confirmationDialog("Remove this ad?", isPresented: $askRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if store.removeFind(find.id) { store.keepTyped(key, nil); dismiss() } }
            Button("Cancel", role: .cancel) {}
        }
    }
    private func said(_ symbol: String, _ hex: String, _ text: String) -> some View {
        HStack(spacing: 10) { IconBadge(symbol: symbol, colour: Color(hex: hex), size: 34); Text(text) }
    }
    private func save() -> Bool {
        guard store.data.thing(find.thingID) != nil else { pasteNote = "This item was removed on another device, so the ad has no place."; return false }
        if findID != nil, store.data.find(find.id) == nil { pasteNote = "This ad was removed on another device."; return false }
        // Only what he changed here: something another device or a newer version changed meanwhile stays.
        var out = find
        if findID != nil, var now = store.data.find(find.id) {
            if find.title != start.title { now.title = find.title }
            if find.price != start.price { now.price = find.price }
            if find.link != start.link { now.link = find.link }
            if find.site != start.site { now.site = find.site }
            if find.seller != start.seller { now.seller = find.seller }
            if find.wantsPaymentFirst != start.wantsPaymentFirst { now.wantsPaymentFirst = find.wantsPaymentFirst }
            if find.canMeet != start.canMeet { now.canMeet = find.canMeet }
            out = now
        }
        guard store.saveFind(out) else { return false }
        store.keepTyped(key, nil)
        return true
    }
    private func take(_ r: AdText.Read) {
        if r.link != nil { sitePicked = false }
        find.take(r, sites: store.data)
        pasteNote = r == .init() ? "No link or price was found in what you copied." : nil
    }
    private func paste(_ items: [NSItemProvider]) {
        for p in items {
            if p.canLoadObject(ofClass: URL.self) { _ = p.loadObject(ofClass: URL.self) { u, _ in Task { @MainActor in if let u { take(AdText.read(u.absoluteString)) } } } }
            else if p.canLoadObject(ofClass: String.self) { _ = p.loadObject(ofClass: String.self) { s, _ in Task { @MainActor in if let s { take(AdText.read(s)) } } } }
        }
    }
}

/// A site of his own, made from a search he did there.
struct SiteSheet: View {
    var siteID: String?
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @Environment(\.dismiss) private var dismiss
    @State private var askRemove = false
    @State private var name = ""
    @State private var word = "lamp"
    @State private var address = ""
    @State private var problem: String?

    var body: some View {
        SavePage(title: siteID == nil ? "Add a site" : "Edit the site", id: "site", canSave: !name.trimmed.isEmpty && (siteID != nil || !address.trimmed.isEmpty), changed: siteID == nil ? !(name + address).trimmed.isEmpty : name != (store.data.site(siteID!)?.name ?? name), action: save) {
            Section {
                Field(name: "Name", symbol: "globe", colour: Theme.services) { TextField("Name", text: $name, prompt: Text("What you call it")).accessibilityIdentifier("site-name") }
            }
            if siteID == nil {
                Section {
                    Field(name: "Search the site for this word", symbol: "magnifyingglass", colour: Theme.item) { TextField("Word", text: $word).addressPad().accessibilityIdentifier("site-word") }
                    Field(name: "Address of the page you get", symbol: "link", colour: Theme.results) { TextField("Address", text: $address, prompt: Text("Paste it here"), axis: .vertical).lineLimit(1...4).addressPad().accessibilityIdentifier("site-address") }
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Theme.warn).accessibilityIdentifier("site-problem") }
                    else { Text("Search the site in your browser, then copy the address of its results. The app puts your own words in place of this one.") }
                }
            } else {
                Section { RemoveButton(text: "Remove this site") { askRemove = true }.accessibilityIdentifier("site-remove") }
            }
        }
        .confirmationDialog("Remove “\(name)”?", isPresented: $askRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if let siteID, store.removeSite(siteID) { dismiss() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Ads you added from it stay.") }
        .onAppear { if let siteID, name.isEmpty { name = store.data.site(siteID)?.name ?? "" } }
    }
    private func save() -> Bool {
        if let siteID, var s = store.data.site(siteID) { s.name = name.trimmed; return store.saveSite(s, tickedFor: nil) }
        guard let a = Site.address(from: address, searchedFor: word) else { problem = "The word “\(word.trimmed)” is not in this address. Search the site for it and copy the address again."; return false }
        return store.saveSite(Site(name: name.trimmed, address: a), tickedFor: desk.thing(store).id)
    }
}

/// A task for PARAGON about one ad.
struct TaskSheet: View {
    var hit: Hit
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var paragon: ParagonDoor
    @State private var text = ""
    @State private var projectID: String?
    @State private var projectTitle = ""
    @State private var problem = false
    @State private var loaded = false

    var body: some View {
        SavePage(title: "Task in PARAGON", save: "Send", id: "task", canSave: !text.trimmed.isEmpty, changed: loaded && text != suggested, action: send) {
            Section {
                Field(name: "Task", symbol: "checklist", colour: Theme.paragon) { TextField("Task", text: $text, axis: .vertical).lineLimit(2...5).accessibilityIdentifier("task-text") }
                if paragon.state == .ready {
                    Field(name: "Project", symbol: "folder.fill", colour: Theme.paragon) { ProjectPicker(projectID: projectID, title: projectTitle) { projectID = $0; projectTitle = $1 }.accessibilityIdentifier("task-project") }
                }
            } footer: {
                if problem { Text("PARAGON's waiting list could not be written. Nothing was sent.").foregroundStyle(Theme.warn) }
                else { Text("The link to the ad comes with it. PARAGON files the task the next time you open it.") }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let t = desk.thing(store)
            text = suggested
            projectID = t.projectID; projectTitle = t.projectTitle
        }
    }
    private var suggested: String { ParagonLine.suggestion(for: hit, site: store.data.site(hit.siteID)?.name ?? "") }
    private func send() -> Bool {
        problem = !paragon.send(text, link: hit.link, projectID: projectID, for: hit.id)
        return !problem
    }
}

/// The sales behind the usual price. Each one leads to its item on Tradera.
struct SoldSheet: View {
    /// "16 Dec" from "2026-12-16".
    static func day(_ text: String) -> String {
        (try? Date(text, strategy: .iso8601.year().month().day()))?.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated)) ?? text
    }
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let found = market.found[desk.thing(store).id]
        let note = "The middle of these sales on Tradera in the last \(found?.period ?? "4 months"). New and broken ones are left out."
        let sold = (found?.sold ?? []).filter(Usual.counts).sorted { ($0.day, $0.id) > ($1.day, $1.id) }
        NavigationStack {
            List {
                if let u = found?.usual {
                    VStack(alignment: .leading, spacing: 6) { Text("Usually sold for \(Money.text(u.price))").font(.headline); PriceRange(usual: u) }.padding(.vertical, 2)
                }
                Section {
                    ForEach(sold) { s in
                        if let url = Web.url(s.link) {
                            Link(destination: url) {
                                HStack(spacing: 10) {
                                    Text(Money.text(s.price)).font(.body.weight(.semibold)).monospacedDigit()
                                    Spacer(minLength: 8)
                                    Text(SoldSheet.day(s.day)).font(.subheadline).foregroundStyle(.secondary)
                                    Image(systemName: "arrow.up.right.square").font(.body).foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle()).accessibilityElement(children: .combine).accessibilityLabel("\(Money.text(s.price)), \(s.title), \(SoldSheet.day(s.day))")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } footer: {
                    #if os(iOS)
                    Text(note)
                    #endif
                }
                #if os(macOS)
                // A list's footer is cut to one line on the Mac.
                Text(note).font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
                #endif
            }
            .tightPage().navigationTitle("Sold for").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("sold-done") } }
        }
        .macSheet().screenID("sold-sheet")
    }
}

/// Everything behind one ad's risk: what raises it, what is not known, what speaks for it, and what to do now.
struct RiskSheet: View {
    var hit: Hit
    @EnvironmentObject private var desk: Desk
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let thing = desk.thing(store), usual = thing.sites.contains(Site.tradera.id) ? market.found[thing.id]?.usual : nil
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) { RiskSign(level: hit.risk.level); Text(hit.title).font(.headline) }.tightRow()
                    if let usual, let p = hit.price, hit.fault == nil {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("This ad: \(Money.text(p))").font(.subheadline.weight(.semibold))
                            PriceRange(usual: usual, price: p)
                        }.tightRow()
                    }
                } footer: { Text("An estimate from what is known, never proof.") }
                part("What to do now", "hand.point.right.fill", Theme.results, hit.risk.advice)
                part("Raises the risk", "arrow.up.circle.fill", Theme.new, hit.risk.raised)
                part("Not known", "questionmark.circle.fill", Theme.new, hit.risk.unknown)
                part("Speaks for the ad", "hand.thumbsup.fill", Theme.item, hit.risk.lowered)
            }
            .formStyle(.grouped).tightPage().navigationTitle("Risk").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("risk-done") } }
        }
        .macSheet().screenID("risk-sheet")
    }
    @ViewBuilder private func part(_ title: String, _ symbol: String, _ colour: Color, _ lines: [String]) -> some View {
        if !lines.isEmpty {
            Section { ForEach(lines, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true).tightRow() } } header: { PartHeading(text: title, symbol: symbol, colour: colour) }
        }
    }
}

/// The one (i): where the usual price comes from and what the risk looks at.
struct AboutPriceSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("The middle price of what sold on Tradera lately. New and broken ones are left out.").fixedSize(horizontal: false, vertical: true).tightRow()
                } header: { PartHeading(text: "Usually sold for", symbol: "chart.bar.fill", colour: Theme.results) }
                Section {
                    ForEach([(Risk.Level.low, "Nothing speaks against it."), (.some, "Something is unclear, or the price was not compared."), (.high, "Something that often goes with fraud.")], id: \.0) { level, text in
                        VStack(alignment: .leading, spacing: 4) { RiskSign(level: level); Text(text).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }.tightRow()
                    }
                } header: { PartHeading(text: "Risk", symbol: "shield.lefthalf.filled", colour: Theme.item) } footer: { Text("It looks at the price, the seller, the address and how you pay. Tap a sign to see why. It is an estimate, never proof.") }
            }
            .formStyle(.grouped).navigationTitle("Price and risk").inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("about-done") } }
        }
        .macSheet().screenID("about-sheet")
    }
}

/// Tradera's key, one step a page. He gets it from Tradera and puts it in himself; it is kept in the keychain.
struct KeySheet: View {
    enum Step: Int, CaseIterable { case account, application, id, key, done }
    @EnvironmentObject private var market: Market
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// Kept while he is at Tradera, also when the app is closed meanwhile. The App Key itself is never kept here.
    @AppStorage("keyStep") private var kept = 0
    @AppStorage("keyAppID") private var appID = ""
    @State private var step = Step.account
    @State private var appKey = ""
    @State private var checking = false
    @State private var changing = false
    @State private var check: Task<Void, Never>?
    @State private var problem: String?
    @State private var result: Market.KeyCheck?
    @State private var askRemove = false
    private var purple: Color { Theme.site("tradera") }
    private var overview: Bool { market.hasKey && !changing && step != .done }

    var body: some View {
        NavigationStack {
            Form {
                if overview {
                    Section {
                        HStack(spacing: 10) { IconBadge(symbol: market.keyWorks ? "checkmark" : "hourglass", colour: purple, size: 34); Text(market.keyWorks ? "Connected" : "Key saved, not checked yet").font(.headline) }.tightRow()
                        Button { changing = true; go(.id) } label: { Label("Change the key", systemImage: "pencil") }.accessibilityIdentifier("key-change")
                        RemoveButton(text: "Remove the key") { askRemove = true }
                    } footer: { if let problem { Text(problem).foregroundStyle(Theme.warn) } }
                } else { page }
            }
            .formStyle(.grouped).tightPage().navigationTitle(overview ? "Tradera" : step == .done ? "Tradera" : "Step \(step.rawValue + 1) of 4").inlineTitle()
            .toolbar {
                if !overview, step != .done { ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { finish() }.accessibilityIdentifier("key-cancel") } }
                else { ToolbarItem(placement: .confirmationAction) { Button { finish() } label: { Text("Done").foregroundStyle(.white) }.mainButton().keyboardShortcut(.cancelAction).accessibilityIdentifier("key-done") } }
            }
        }
        .interactiveDismissDisabled(!overview && step != .done && step != .account)
        .macSheet().screenID("key-sheet").onDisappear { check?.cancel() }
        .onAppear {
            if let s = LaunchArg.value("-keyStep").flatMap(Int.init).flatMap(Step.init) { step = s; if s == .done { result = .works(1240) } }
            else if !market.hasKey { step = Step(rawValue: min(kept, Step.key.rawValue)) ?? .account }
        }
        .confirmationDialog("Remove the key?", isPresented: $askRemove, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { if market.saveKey(nil) { finish() } else { problem = "The key could not be removed from the keychain." } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Tradera's ads stop showing on all your devices until you type it again.") }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .account:
            section("person.crop.circle.fill.badge.plus", "Make a free account at Tradera's page for developers", ["You do not have to be one. This account is separate from the one you buy with.", "“Developer/Company Name” can be your own name.", "Your browser can remember the password."]) {
                Button { openURL(TraderaAPI.register) } label: { Label("Open the page", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: purple)).accessibilityIdentifier("key-open")
            }
            buttons("I have an account")
        case .application:
            section("app.badge.fill", "Create an application there", ["Sign in and create a new application.", "Any name will do, for example Reuse.", "Tradera then shows two values: App ID and App Key."]) {
                Button { openURL(TraderaAPI.login) } label: { Label("Open the page", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButton(colour: purple))
            }
            buttons("I see both values")
        case .id:
            value("App ID", "number", "Copy the App ID, a number, and paste it here.") { TextField("App ID", text: $appID).numberPad().accessibilityIdentifier("key-id") } paste: { appID = $0.filter(\.isNumber) }
            buttons("Next", can: !appID.trimmed.isEmpty)
        case .key:
            value("App Key", "key.fill", "Copy the App Key, the long one, and paste it here.") { SecureField("App Key", text: $appKey).accessibilityIdentifier("key-key") } paste: { appKey = $0.trimmed }
            buttons(checking ? "Checking…" : "Check the key", can: !appKey.trimmed.isEmpty && !checking)
        case .done:
            Section {
                if case .works(let n)? = result {
                    HStack(spacing: 10) { IconBadge(symbol: "checkmark", colour: purple, size: 40); VStack(alignment: .leading) { Text("It works").font(.headline); Text("Tradera has \(n.formatted(.number.locale(Locale(identifier: "sv_SE")))) ads for “lampa” right now.").font(.subheadline).foregroundStyle(.secondary) } }.tightRow().accessibilityElement(children: .combine).accessibilityIdentifier("key-works")
                } else if case .notNow(let why)? = result {
                    HStack(spacing: 10) { IconBadge(symbol: "hourglass", colour: purple, size: 40); VStack(alignment: .leading) { Text("Saved, not checked yet").font(.headline); Text(why).font(.subheadline).foregroundStyle(.secondary) } }.tightRow().accessibilityElement(children: .combine)
                }
            }
        }
    }
    private func section(_ symbol: String, _ title: String, _ lines: [String], @ViewBuilder _ button: () -> some View) -> some View {
        Section {
            HStack(spacing: 10) { IconBadge(symbol: symbol, colour: purple, size: 40); Text(title).font(.headline).fixedSize(horizontal: false, vertical: true) }.tightRow()
            ForEach(lines, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).tightRow() }
            button().tightRow()
        }
    }
    private func value(_ name: String, _ symbol: String, _ line: String, @ViewBuilder field: () -> some View, paste: @escaping (String) -> Void) -> some View {
        Section {
            Text(line).font(.headline).fixedSize(horizontal: false, vertical: true).tightRow()
            Field(name: name, symbol: symbol, colour: purple) { field() }
            PasteButton(payloadType: String.self) { if let t = $0.first { Task { @MainActor in paste(t); problem = nil } } }.buttonBorderShape(.capsule).tightRow()
        } footer: {
            if let problem { Text(problem).foregroundStyle(Theme.warn).accessibilityIdentifier("key-problem") }
            else if step == .key { Text("Kept in your keychain, never in the app's file.") }
        }
    }
    private func buttons(_ next: String, can: Bool = true) -> some View {
        Section {
            HStack {
                if step != .account { Button("Back") { go(Step(rawValue: step.rawValue - 1)!) }.buttonStyle(SoftButton(colour: Theme.new)).accessibilityIdentifier("key-back") }
                Spacer()
                Button { guard can else { return }; step == .key ? tryKey() : go(Step(rawValue: step.rawValue + 1)!) } label: { Text(next) }.mainButton(purple, ready: can).accessibilityIdentifier("key-next")
            }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
    }
    private func go(_ s: Step) { problem = nil; step = s; if !Store.isDemo && !Store.isUITesting { kept = s.rawValue } }
    private func finish() { check?.cancel(); kept = 0; appID = ""; dismiss() }
    private func tryKey() {
        let key = TraderaAPI.Key(appID: appID, appKey: appKey)
        checking = true; problem = nil
        check = Task {
            let r = await market.check(key)
            // Cancel means nothing is kept, also while Tradera is still being asked.
            guard !Task.isCancelled else { return }
            checking = false
            if r == .refused { problem = "Tradera did not accept these two values. Go back, check the App ID, then paste both again."; return }
            var works = false
            if case .works = r { works = true }
            guard market.saveKey(key, works: works) else { problem = "The key could not be saved in the keychain."; return }
            appKey = ""; result = r; step = .done
        }
    }
}
