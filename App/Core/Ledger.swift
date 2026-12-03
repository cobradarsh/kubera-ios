import Foundation

struct LoanInfo: Codable, Hashable {
    var lender: String
    var emi: Double
    var nextDue: Date
    var account: String?
}

/// Everything the app keeps, in one Codable value (written to Application Support as JSON).
struct LedgerState: Codable {
    var version = 1
    var txns: [Txn] = []
    var rules: [String: Rule] = [:]
    var balances: [String: AccountBalance] = [:]
    var turnovers: [String: Turnover] = [:]
    var mandates: [MandateHint] = []
    var loans: [String: LoanInfo] = [:]
    var trades: [String: TradeDay] = [:]
    var manual: [ManualItem] = []
    var snapshots: [NetWorthSnapshot] = []
    var customCategories: [Category] = []
    var budgets: [String: Double] = [:]
    var userHolidays: [Holiday] = []
    /// Progress markers for each source.
    var lastSMSRowID: Int64 = 0
    var inboxOffsets: [String: UInt64] = [:]
    var mailUIDValidity: UInt32 = 0
    var mailHighestUID: UInt32 = 0
    var lastScreenshotScan: Date?
    var seenAssets: [String] = []
    var ignoredCount: Int = 0
    /// Accounts you removed and when, so their older balance messages (read again) do not bring them back.
    var removedAccounts: [String: Date] = [:]
    /// Saved entries that could not be read when loading (not saved): the loader keeps a copy of the file then.
    var droppedOnLoad = 0

    init() {}

    private enum CodingKeys: String, CodingKey {
        case version, txns, rules, balances, turnovers, mandates, loans, trades, manual, snapshots, customCategories, budgets,
             userHolidays, lastSMSRowID, inboxOffsets, mailUIDValidity, mailHighestUID, lastScreenshotScan, seenAssets, ignoredCount,
             removedAccounts
    }

    // Each list is read entry by entry: one damaged entry is left out instead of the whole file failing.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var dropped = 0
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        txns = c.lossyList(.txns, dropped: &dropped)
        rules = c.lossyMap(.rules, dropped: &dropped)
        balances = c.lossyMap(.balances, dropped: &dropped)
        turnovers = c.lossyMap(.turnovers, dropped: &dropped)
        mandates = c.lossyList(.mandates, dropped: &dropped)
        loans = c.lossyMap(.loans, dropped: &dropped)
        trades = c.lossyMap(.trades, dropped: &dropped)
        manual = c.lossyList(.manual, dropped: &dropped)
        snapshots = c.lossyList(.snapshots, dropped: &dropped)
        customCategories = c.lossyList(.customCategories, dropped: &dropped)
        budgets = c.lossyMap(.budgets, dropped: &dropped)
        userHolidays = c.lossyList(.userHolidays, dropped: &dropped)
        lastSMSRowID = (try? c.decodeIfPresent(Int64.self, forKey: .lastSMSRowID)) ?? 0
        inboxOffsets = c.lossyMap(.inboxOffsets, dropped: &dropped)
        mailUIDValidity = (try? c.decodeIfPresent(UInt32.self, forKey: .mailUIDValidity)) ?? 0
        mailHighestUID = (try? c.decodeIfPresent(UInt32.self, forKey: .mailHighestUID)) ?? 0
        lastScreenshotScan = try? c.decodeIfPresent(Date.self, forKey: .lastScreenshotScan)
        seenAssets = c.lossyList(.seenAssets, dropped: &dropped)
        ignoredCount = (try? c.decodeIfPresent(Int.self, forKey: .ignoredCount)) ?? 0
        removedAccounts = c.lossyMap(.removedAccounts, dropped: &dropped)
        droppedOnLoad = dropped
    }
}

/// One saved entry, or nil when it cannot be read.
private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

private extension KeyedDecodingContainer {
    func lossyList<T: Decodable>(_ key: Key, dropped: inout Int) -> [T] {
        guard let items = try? decodeIfPresent([Lossy<T>].self, forKey: key) else {
            if contains(key) { dropped += 1 }
            return []
        }
        let kept = items.compactMap { $0.value }
        dropped += items.count - kept.count
        return kept
    }

    func lossyMap<T: Decodable>(_ key: Key, dropped: inout Int) -> [String: T] {
        guard let items = try? decodeIfPresent([String: Lossy<T>].self, forKey: key) else {
            if contains(key) { dropped += 1 }
            return [:]
        }
        let kept = items.compactMapValues { $0.value }
        dropped += items.count - kept.count
        return kept
    }
}

struct IngestReport {
    var messages = 0
    var added = 0
    var duplicates = 0
    var balances = 0
    var ignored = 0
    var other = 0
    var newUncategorized = 0
    var lookups: [String] = []         // counterparty keys worth a web lookup
    var addedIDs: [String] = []

    mutating func merge(_ o: IngestReport) {
        messages += o.messages; added += o.added; duplicates += o.duplicates; balances += o.balances
        ignored += o.ignored; other += o.other; newUncategorized += o.newUncategorized
        lookups += o.lookups; addedIDs += o.addedIDs
    }
}

/// The rules for turning messages into the ledger. Pure: no files, no UI, no network.
struct Ledger {
    var state: LedgerState
    let db: MerchantDB

    init(state: LedgerState, db: MerchantDB) {
        self.state = state
        self.db = db
    }

    /// Built-in categories, then yours (an id is listed once: older versions could save a name twice).
    var categories: [Category] {
        var seen = Set<String>()
        return (Category.builtIns + state.customCategories).filter { seen.insert($0.id).inserted }
    }

    // MARK: Your categories

    /// A name as it is compared: capitals and extra spaces do not count.
    static func categoryNameKey(_ name: String) -> String {
        name.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The category already called `name`, if any (`except`: the one being renamed).
    func category(named name: String, except id: String? = nil) -> Category? {
        let key = Ledger.categoryNameKey(name)
        return categories.first { $0.id != id && Ledger.categoryNameKey($0.name) == key }
    }

    /// Visible payments in a category.
    func paymentCount(in id: String) -> Int {
        state.txns.reduce(0) { $0 + ($1.category == id && !$1.isDuplicate ? 1 : 0) }
    }

    /// One line of text, tidied: nil when empty.
    static func oneLine(_ s: String?) -> String? {
        guard let s = s else { return nil }
        let t = s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return t.isEmpty ? nil : t
    }

    /// A new category of yours. nil when the name is empty or another category has it.
    mutating func addCategory(name: String, about: String? = nil, symbol: String, colorHex: String, kind: CategoryKind) -> Category? {
        let clean = name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !clean.isEmpty, category(named: clean) == nil else { return nil }
        var slug = MerchantDB.normalize(clean).replacingOccurrences(of: " ", with: "-")
        if slug.isEmpty { slug = "c" }
        let used = Set(categories.map { $0.id })
        var id = "custom." + slug
        var n = 2
        while used.contains(id) { id = "custom.\(slug)-\(n)"; n += 1 }
        let c = Category(id: id, name: clean, symbol: symbol, colorHex: colorHex, kind: kind, builtIn: false, about: Ledger.oneLine(about))
        state.customCategories.append(c)
        return c
    }

    /// Changes one of your categories (name, icon, colour, what it counts as); its id stays. False for a built-in
    /// one, or a name another category has.
    @discardableResult
    mutating func updateCategory(_ c: Category) -> Bool {
        guard let i = state.customCategories.firstIndex(where: { $0.id == c.id }) else { return false }
        let clean = c.name.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !clean.isEmpty, category(named: clean, except: c.id) == nil else { return false }
        var u = c
        u.name = clean
        u.about = Ledger.oneLine(c.about)
        u.builtIn = false
        state.customCategories[i] = u
        return true
    }

    /// Deletes one of your categories. Its payments (hidden repeats too), rules and bill notices move to `target`;
    /// moved to Uncategorised, the payments are sorted again and its rules go. Its budget goes. False for a built-in
    /// category or a target that is not a category.
    @discardableResult
    mutating func removeCategory(id: String, moveTo target: String) -> Bool {
        guard state.customCategories.contains(where: { $0.id == id }), target != id,
              categories.contains(where: { $0.id == target }) else { return false }
        state.customCategories.removeAll { $0.id == id }
        let unsort = target == Category.uncategorized
        for i in state.txns.indices {
            if state.txns[i].category == id {
                state.txns[i].category = target
                if unsort { state.txns[i].categorySource = .none }
            }
            if state.txns[i].suggestion == id {
                state.txns[i].suggestion = nil
                state.txns[i].suggestionNote = nil
            }
        }
        for (key, r) in state.rules where r.category == id {
            if unsort { state.rules[key] = nil } else { state.rules[key]?.category = target }
        }
        for i in state.mandates.indices where state.mandates[i].category == id {
            state.mandates[i].category = unsort ? nil : target
        }
        state.budgets[id] = nil
        if unsort { recategorize(onlyUnsorted: true) }
        return true
    }

    var categoryKinds: [String: CategoryKind] {
        var m: [String: CategoryKind] = [:]
        for c in categories { m[c.id] = c.kind }
        return m
    }

    // MARK: Ingest

    mutating func ingest(_ messages: [RawMessage]) -> IngestReport {
        var report = IngestReport()
        var index = Set(state.txns.map { $0.id })
        var categorizer = makeCategorizer()
        for m in messages.sorted(by: { $0.date < $1.date }) {
            report.messages += 1
            let items = MessageParser.parse(m)
            for (i, item) in items.enumerated() {
                switch item {
                case .txn(let p):
                    let id = i == 0 ? m.id : "\(m.id)#\(i)"
                    if index.contains(id) { continue }
                    var t = Txn(id: id, date: p.when ?? m.date, amount: p.amount, direction: p.direction)
                    t.counterparty = p.counterparty ?? ""
                    t.vpa = p.vpa
                    t.counterpartyKey = Categorizer.key(counterparty: p.counterparty, vpa: p.vpa)
                    t.instrument = p.instrument
                    t.bank = p.bank
                    t.last4 = p.last4
                    t.ref = p.ref
                    t.balanceAfter = p.balanceAfter
                    t.raw = m.text
                    t.source = m.source
                    t.sender = m.sender
                    t.isPrimary = p.isPrimary
                    t.hint = p.hint
                    t.pattern = p.pattern
                    // Link repeats first: a notification may give the bank SMS a readable payee name.
                    let dup = linkDuplicate(&t)
                    if dup { report.duplicates += 1 }
                    apply(categorizer.categorize(t, hint: t.hint), to: &t)
                    state.txns.append(t)
                    index.insert(id)
                    report.added += 1
                    report.addedIDs.append(id)
                    if !t.isDuplicate && t.direction == .debit && t.category == Category.uncategorized {
                        report.newUncategorized += 1
                        if t.lookupState == .pending && !t.counterpartyKey.isEmpty { report.lookups.append(t.counterpartyKey) }
                    }
                    if let v = t.vpa?.lowercased(), !v.hasPrefix("*"), learnable(t.categorySource) {
                        categorizer.knownVPAs[v] = (t.category, t.counterparty)
                    }
                case let .balance(inst, last4, kind, amount, asOf):
                    updateBalance(institution: inst, last4: last4, kind: kind, amount: amount, asOf: asOf)
                    report.balances += 1
                case let .brokerBalance(broker, fund, securities, asOf):
                    updateBalance(institution: broker, last4: nil, kind: .broker, amount: fund + securities, asOf: asOf)
                    report.balances += 1
                case .turnover(let t):
                    state.turnovers[t.id] = t
                    report.other += 1
                case .mandate(let h):
                    if !state.mandates.contains(where: { abs($0.amount - h.amount) < 0.01 && Cal.sameDay($0.due, h.due) }) {
                        state.mandates.append(h)
                    }
                    // Keep the newest notices by count, not by today's date: history is read months later.
                    if state.mandates.count > 300 {
                        state.mandates.sort { $0.due < $1.due }
                        state.mandates.removeFirst(state.mandates.count - 300)
                    }
                    report.other += 1
                case let .loanDue(lender, amount, due, account):
                    state.loans[lender] = LoanInfo(lender: lender, emi: amount, nextDue: due, account: account)
                    report.other += 1
                case .ignored:
                    report.ignored += 1
                    state.ignoredCount += 1
                }
            }
        }
        // Mandate notices can arrive a day before the debit they explain: sort again what is still unsorted.
        if report.added > 0 { recategorize(onlyUnsorted: true) }
        state.txns.sort { $0.date < $1.date }
        return report
    }

    /// Reads saved notification and e-mail entries again with the current parser and drops the ones it now skips
    /// (a newer version learned they are news or adverts). Anything you edited is kept. Returns how many went.
    @discardableResult
    mutating func revalidateSecondary() -> Int {
        var removedIDs = Set<String>()
        state.txns.removeAll { t in
            guard t.source == .notification || t.source == .email, t.categorySource != .user, t.note == nil, !t.raw.isEmpty else { return false }
            let m = RawMessage(id: t.id, date: t.date, sender: t.sender ?? "", text: t.raw, source: t.source)
            let stillTxn = MessageParser.parse(m).contains { if case .txn = $0 { return true }; return false }
            if !stillTxn { removedIDs.insert(t.id) }
            return !stillTxn
        }
        if !removedIDs.isEmpty {
            for i in state.txns.indices where state.txns[i].duplicateOf.map({ removedIDs.contains($0) }) ?? false {
                state.txns[i].duplicateOf = nil
            }
        }
        return removedIDs.count
    }

    func makeCategorizer() -> Categorizer {
        var known: [String: (category: String, name: String?)] = [:]
        for t in state.txns where !t.isDuplicate && learnable(t.categorySource) {
            if let v = t.vpa?.lowercased(), !v.hasPrefix("*"), t.category != Category.uncategorized {
                known[v] = (t.category, t.counterparty)
            }
        }
        return Categorizer(db: db, rules: state.rules, knownVPAs: known, mandates: state.mandates, categoryKinds: categoryKinds)
    }

    private func learnable(_ s: CategorySource) -> Bool {
        s == .user || s == .rule || s == .merchant || s == .claude || s == .web
    }

    private func apply(_ r: Categorization, to t: inout Txn) {
        guard t.categorySource != .user else { return }
        t.category = r.category
        t.categorySource = r.source
        if let n = r.displayName, !n.isEmpty { t.counterparty = n }
        // Once a person (here, or by a web lookup or Claude), always a person: people are never looked up.
        t.isPerson = t.isPerson || r.isPerson
        if r.suggestion != nil { t.suggestion = r.suggestion }
        if r.category != Category.uncategorized { t.suggestion = nil; t.suggestionNote = nil }
        if r.wantsLookup && !t.isPerson && t.lookupState == .none { t.lookupState = .pending }
    }

    // MARK: Duplicates

    /// Links `t` to an existing record of the same payment, or an existing confirmation to `t`.
    /// Two primary records (two bank SMS) are never merged unless they carry the same reference number.
    mutating func linkDuplicate(_ t: inout Txn) -> Bool {
        // Same reference number.
        if let r = t.ref, r.count >= 6,
           let j = state.txns.lastIndex(where: { $0.ref == r && $0.direction == t.direction && abs($0.amount - t.amount) < 0.01 && $0.duplicateOf == nil }) {
            merge(newer: &t, existingAt: j, sameRef: true)
            return true
        }
        var best: (index: Int, gap: TimeInterval)?
        for (j, c) in state.txns.enumerated().reversed() {
            if c.duplicateOf != nil || c.direction != t.direction || abs(c.amount - t.amount) >= 0.01 { continue }
            if c.isPrimary && t.isPrimary { continue }
            let gap = abs(c.date.timeIntervalSince(t.date))
            let bankSide = (c.source == .sms && t.source == .sms)
            let window: TimeInterval = bankSide ? 36 * 3600 : 2 * 3600
            if gap > window { continue }
            if let a = c.last4, let b = t.last4, a != b { continue }
            // Different reference numbers: different payments.
            if let a = c.ref, let b = t.ref, a != b { continue }
            // An app, mail sender or SMS sender tells each payment once: two of its messages are two payments
            // (unless it is the same message seen again).
            if !c.isPrimary && !t.isPrimary && sameSender(c, t) && !sameMessage(c, t) { continue }
            // Already confirmed by a message like this one: this one is about another payment.
            if state.txns.contains(where: { $0.duplicateOf == c.id && $0.pattern == t.pattern && sameSender($0, t) && !sameMessage($0, t) }) {
                continue
            }
            if best == nil || gap < best!.gap { best = (j, gap) }
        }
        if let b = best {
            merge(newer: &t, existingAt: b.index, sameRef: false)
            return true
        }
        return false
    }

    /// SMS by sender code (the "AD-" / "VM-" prefix and the filter tag vary), others by app or mail address. A mail
    /// app shows mail from many senders: there the mail's sender (the title, first in the text) must match too.
    private func sameSender(_ a: Txn, _ b: Txn) -> Bool {
        guard a.source == b.source else { return false }
        let x = a.sender ?? "", y = b.sender ?? ""
        if a.source == .sms, let cx = MessageParser.senderInfo(x).code, let cy = MessageParser.senderInfo(y).code {
            return cx == cy
        }
        guard x.lowercased() == y.lowercased() else { return false }
        if a.source == .notification && Ledger.mailApps.contains(x.lowercased()) {
            return a.raw.components(separatedBy: " · ").first == b.raw.components(separatedBy: " · ").first
        }
        return true
    }

    private static let mailApps: Set<String> = ["com.google.gmail", "com.apple.mobilemail"]

    /// One message seen again: a notification whose text the app changed (ids are "ntf:<app>:<request id>:<text
    /// hash>"), or the same text at the same moment under a new id (mail read again after Gmail renumbered it).
    private func sameMessage(_ a: Txn, _ b: Txn) -> Bool {
        if !a.raw.isEmpty && a.raw == b.raw && abs(a.date.timeIntervalSince(b.date)) < 1 { return true }
        func request(_ id: String) -> String? {
            guard id.hasPrefix("ntf:"), let r = id.range(of: ":", options: .backwards) else { return nil }
            return String(id[..<r.lowerBound])
        }
        guard let x = request(a.id), let y = request(b.id) else { return false }
        return x == y
    }

    /// Keeps the primary record visible and the other one as its duplicate, carrying over what is useful.
    private mutating func merge(newer t: inout Txn, existingAt j: Int, sameRef: Bool) {
        var c = state.txns[j]
        let newIsPrimary = t.isPrimary && !c.isPrimary
        if newIsPrimary {
            c.duplicateOf = t.id
            if c.categorySource == .user { t.category = c.category; t.categorySource = .user }
            enrich(&t, from: c, sameRef: sameRef)
            state.txns[j] = c
        } else {
            t.duplicateOf = c.id
            let hint = c.hint
            enrich(&c, from: t, sameRef: sameRef)
            // The confirmation said what kind of money it was (a card's excess balance back, a broker payout).
            if c.hint != hint { apply(makeCategorizer().categorize(c, hint: c.hint), to: &c) }
            state.txns[j] = c
        }
    }

    /// A notification or e-mail often names the payee where the bank SMS shows only a UPI ID, or says what kind of
    /// money it was. A record linked by amount and time alone may be another payment: its UPI ID and reference
    /// number go only onto another confirmation, and its kind only onto the same account.
    private func enrich(_ primary: inout Txn, from other: Txn, sameRef: Bool) {
        let weak = primary.counterparty.isEmpty || primary.counterparty.contains("@") || primary.counterparty.hasPrefix("*")
        if weak, !other.counterparty.isEmpty, !other.counterparty.contains("@") {
            primary.counterparty = other.counterparty
            // The merchant list renamed the confirmation to its own display name ("Gas" for "Indane Gas"), which no
            // alias matches: say so, so the categoriser finds the merchant by that name.
            if other.categorySource == .merchant && primary.categorySource == .none {
                primary.categorySource = .merchant
                primary.category = other.category
            }
        }
        if sameRef || !primary.isPrimary {
            if primary.vpa == nil { primary.vpa = other.vpa }
            if primary.ref == nil { primary.ref = other.ref }
        }
        if primary.hint == .none, sameRef || (primary.last4 != nil && primary.last4 == other.last4) {
            primary.hint = other.hint
        }
    }

    // MARK: Categories

    /// Sets a category by hand; `remember` makes a rule for this payee and applies it to the others.
    mutating func setCategory(_ id: String, category: String, remember: Bool, label: String?) {
        guard let i = state.txns.firstIndex(where: { $0.id == id }) else { return }
        state.txns[i].category = category
        state.txns[i].categorySource = .user
        state.txns[i].suggestion = nil
        state.txns[i].suggestionNote = nil
        if let l = label?.trimmed, !l.isEmpty { state.txns[i].counterparty = l }
        let key = state.txns[i].counterpartyKey
        if remember && !key.isEmpty {
            state.rules[key] = Rule(key: key, category: category, label: label?.trimmed ?? state.txns[i].counterparty)
            recategorize(onlyUnsorted: false, key: key)
        }
    }

    mutating func removeRule(_ key: String) {
        state.rules[key] = nil
        recategorize(onlyUnsorted: false, key: key)
    }

    /// Runs the categoriser again. Never touches your own choices, nor web / Claude answers unless a rule now applies.
    /// With `key` (a rule for that payee changed) only what the rule can change: that payee's payments, and masked
    /// UPI IDs ("*iggy@icici") that may stand for one of its UPI IDs.
    mutating func recategorize(onlyUnsorted: Bool, key: String? = nil) {
        var fullIDs = Set<String>()
        if let k = key {
            if k.hasPrefix("vpa:") { fullIDs.insert(String(k.dropFirst(4))) }
            for t in state.txns where t.counterpartyKey == k {
                if let v = t.vpa?.lowercased() { fullIDs.insert(v) }
            }
        }
        let c = makeCategorizer()
        for i in state.txns.indices {
            let t = state.txns[i]
            if let k = key, t.counterpartyKey != k {
                guard let v = t.vpa?.lowercased(), v.hasPrefix("*"), v.count > 3 else { continue }
                let tail = String(v.dropFirst())
                if !fullIDs.contains(where: { !$0.hasPrefix("*") && $0.hasSuffix(tail) }) { continue }
            }
            if t.categorySource == .user { continue }
            if onlyUnsorted && t.category != Category.uncategorized { continue }
            if t.categorySource == .web || t.categorySource == .claude {
                guard state.rules[t.counterpartyKey] != nil else { continue }
            }
            var copy = t
            apply(c.categorize(copy, hint: copy.hint), to: &copy)
            state.txns[i] = copy
        }
    }

    /// Answer of a web lookup or Claude for one payee key.
    mutating func applyLookup(key: String, category: String?, confident: Bool, note: String?, source: CategorySource, person: Bool, name: String?) {
        for i in state.txns.indices where state.txns[i].counterpartyKey == key {
            var t = state.txns[i]
            guard t.categorySource == .none || t.category == Category.uncategorized else { continue }
            t.lookupState = .done
            if person {
                t.isPerson = true
                t.suggestion = Category.people
            } else if let c = category {
                if confident {
                    t.category = c
                    t.categorySource = source
                    t.suggestion = nil
                } else {
                    t.suggestion = c
                }
            }
            if let n = name, !n.isEmpty, t.counterparty.isEmpty || t.counterparty.uppercased() == t.counterparty { t.counterparty = n }
            t.suggestionNote = note
            state.txns[i] = t
        }
    }

    mutating func markLookup(key: String, state newState: LookupState) {
        for i in state.txns.indices where state.txns[i].counterpartyKey == key && state.txns[i].lookupState == .pending {
            state.txns[i].lookupState = newState
        }
    }

    var uncategorized: [Txn] {
        state.txns.filter { !$0.isDuplicate && !$0.excluded && $0.direction == .debit && $0.category == Category.uncategorized }
            .sorted { $0.date > $1.date }
    }

    // MARK: Balances

    static func accountID(institution: String, last4: String?, kind: AccountKind) -> String {
        kind == .broker ? "broker|\(institution)" : "\(institution)|\(last4 ?? "-")"
    }

    /// The names a day's P&L is saved under (the pickers add "Other").
    static let tradingNames = ["Dhan", "Kite", "Kotak Neo", "Upstox", "Groww", "Angel One", "ICICI Direct", "Fyers", "5paisa"]

    /// A bank's name as messages give it when it is a known one ("hdfc bank" -> "HDFC Bank", "State Bank of India" -> "SBI").
    static func bankName(_ typed: String) -> String {
        MessageParser.institution(code: nil, text: typed) ?? typed
    }

    /// A bank's name without capitals and filler words: "HDFC", "Hdfc bank" and "HDFC Bank" are one bank.
    static func bankKey(_ name: String) -> String {
        let fillers: Set<String> = ["bank", "the", "ltd", "limited"]
        return bankName(name).lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            .filter { !fillers.contains($0) }.joined(separator: " ")
    }

    static func sameBank(_ a: String, _ b: String) -> Bool {
        let x = bankKey(a), y = bankKey(b)
        return !x.isEmpty && !y.isEmpty && (x == y || x.hasPrefix(y + " ") || y.hasPrefix(x + " "))
    }

    /// Account digits agree when either is missing or one ends with the other ("234" and "1234").
    static func sameDigits(_ a: String?, _ b: String?) -> Bool {
        guard let a = a, let b = b, !a.isEmpty, !b.isEmpty else { return true }
        return a.hasSuffix(b) || b.hasSuffix(a)
    }

    /// The listed account these details name: the same id, the same broker under another of its names, or the same
    /// bank and digits written another way. With `handAddedOnly`, an account that messages listed is found only by
    /// its exact id, so two accounts at one bank stay two.
    func listedAccount(institution: String, last4: String?, kind: AccountKind, handAddedOnly: Bool) -> AccountBalance? {
        if let exact = state.balances[Ledger.accountID(institution: institution, last4: last4, kind: kind)] { return exact }
        let candidates = state.balances.values.filter { $0.kind == kind && (!handAddedOnly || $0.handAdded) }.sorted { $0.id < $1.id }
        if kind == .broker {
            let key = Ledger.brokerKey(institution)
            return candidates.first { Ledger.brokerKey($0.institution) == key }
        }
        return candidates.first { Ledger.sameBank($0.institution, institution) && Ledger.sameDigits($0.last4, last4) }
    }

    /// A balance read from a message. The newest figure by its own date is the account's balance, so one you typed
    /// after that date stays.
    mutating func updateBalance(institution: String, last4: String?, kind: AccountKind, amount: Double, asOf: Date) {
        let id = Ledger.accountID(institution: institution, last4: last4, kind: kind)
        // An account you removed: its older messages (read again) do not bring it back, a newer one does.
        if let gone = state.removedAccounts[id] {
            if asOf <= gone { return }
            state.removedAccounts[id] = nil
        }
        // An account you added by hand under a looser name ("hdfc", no digits) is this one: it takes the message's
        // name and digits instead of a second account appearing. A trading account is one per broker.
        if state.balances[id] == nil,
           let old = listedAccount(institution: institution, last4: last4, kind: kind, handAddedOnly: kind != .broker), old.id != id {
            var moved = old
            state.balances[old.id] = nil
            moved.id = id
            moved.institution = institution
            moved.last4 = last4
            state.balances[id] = moved
        }
        let isNew = state.balances[id] == nil
        var b = state.balances[id] ?? AccountBalance(id: id, institution: institution, last4: last4, kind: kind, balance: amount, asOf: asOf)
        // The same message read again is not a new point (a trading account's is known by its day: older versions
        // stamped it at 00:00, now it is the end of the day).
        let known = b.history.contains { p in
            if p.typed == true || abs(p.balance - amount) >= 0.01 { return false }
            if abs(p.date.timeIntervalSince(asOf)) < 60 { return true }
            return kind == .broker && Cal.sameDay(p.date, asOf)
        }
        if !known {
            b.history.append(BalancePoint(date: asOf, balance: amount))
            b.history.sort { $0.date < $1.date }
            if b.history.count > 400 { b.history.removeFirst(b.history.count - 400) }
        }
        // A message read again never undoes a figure typed since it first came.
        if isNew || (asOf >= b.asOf && (!known || !b.typed)) {
            b.balance = amount
            b.asOf = asOf
            b.typed = false
        }
        state.balances[id] = b
    }

    /// Your own changes to an account. `typed` is a balance you entered: the account's figure from `now` on, until a
    /// newer message (or you) says otherwise.
    mutating func editAccount(id: String, nickname: String?, include: Bool, follow: Bool, typed amount: Double?, now: Date = Date()) {
        guard var b = state.balances[id] else { return }
        b.nickname = nickname
        b.includeInNetWorth = include
        b.follow = follow
        if let a = amount {
            b.history.append(BalancePoint(date: now, balance: a, typed: true))
            b.history.sort { $0.date < $1.date }
            if b.history.count > 400 { b.history.removeFirst(b.history.count - 400) }
            b.balance = a
            b.asOf = now
            b.typed = true
        }
        state.balances[id] = b
    }

    /// An account added by hand, under the name messages use for it when that is known. False when it is already
    /// listed, also under another form of its name.
    mutating func addAccount(institution: String, last4: String?, kind: AccountKind, nickname: String?, amount: Double, now: Date = Date()) -> Bool {
        let typedName = institution.trimmed
        let name = kind == .broker ? (MessageParser.isBroker(typedName) ? MessageParser.brokerName(typedName) : typedName) : Ledger.bankName(typedName)
        guard !name.isEmpty, listedAccount(institution: name, last4: last4, kind: kind, handAddedOnly: false) == nil else { return false }
        let id = Ledger.accountID(institution: name, last4: last4, kind: kind)
        state.removedAccounts[id] = nil
        state.balances[id] = AccountBalance(id: id, institution: name, last4: last4, kind: kind, balance: amount, asOf: now,
                                            nickname: nickname, history: [BalancePoint(date: now, balance: amount, typed: true)], typed: true)
        return true
    }

    mutating func removeAccount(id: String, now: Date = Date()) {
        guard state.balances[id] != nil else { return }
        state.balances[id] = nil
        state.removedAccounts[id] = now
    }

    /// One key per broker, whichever name it goes by: the names a day's P&L is saved under ("Kite", "Kotak Neo") and
    /// the brokers' own names in bank and exchange messages ("Zerodha", "Kotak Securities").
    static func brokerKey(_ name: String) -> String {
        let n = (MessageParser.isBroker(name) ? MessageParser.brokerName(name) : name).lowercased().trimmed
        switch n {
        case "kite": return "zerodha"
        case "kotak neo": return "kotak securities"
        default: return n
        }
    }

    /// The account name for a broker picked by its trading name, as the exchange's balance SMS names it.
    static func brokerInstitution(_ tradingName: String) -> String {
        switch tradingName {
        case "Kite": return "Zerodha"
        case "Kotak Neo": return "Kotak Securities"
        default: return tradingName
        }
    }

    private static let namedBrokerKeys = Set(tradingNames.map { brokerKey($0) })

    /// What a trading account's balance is made of: the last figure a message reported or you typed, and what has
    /// moved it since.
    struct Flow {
        var base: Double
        var baseDate: Date
        var typed: Bool
        /// Sent to the broker / received back / saved P&L less charges, since the base figure.
        var added = 0.0
        var paidOut = 0.0
        var pnl = 0.0
        var transfers = 0
        var days = 0
        /// Days with exchange turnover since then and no P&L saved: they are not in the figure.
        var missingDays = 0
        /// The balance after all of that, taken in date order.
        var now = 0.0
        /// A payout was more than the account held by these figures, so an earlier day's P&L is missing. A broker
        /// cannot pay out more than the account holds: that payout counts only down to zero.
        var short = false
        var moved: Bool { transfers > 0 || days > 0 }
    }

    /// For a trading account that follows funds and P&L: its base figure and what moved it, up to `end` (now when
    /// nil). nil for other accounts, and when the account's history starts after `end`.
    func flow(_ b: AccountBalance, upTo end: Date? = nil) -> Flow? {
        guard b.kind == .broker, b.follow else { return nil }
        var f: Flow
        if let e = end, b.asOf > e {
            guard let p = b.history.last(where: { $0.date <= e }) else { return nil }
            f = Flow(base: p.balance, baseDate: p.date, typed: p.typed ?? false)
        } else {
            f = Flow(base: b.balance, baseDate: b.asOf, typed: b.typed)
        }
        let baseDay = Cal.startOfDay(f.baseDate)
        let nextDay = Cal.addDays(1, to: baseDay)
        // A typed balance holds from that moment. A message gives the balance at the end of its day.
        let moneyFrom = f.typed ? f.baseDate : nextDay
        // A day's P&L counts from the next day on; the same day's only when the balance was typed before the market opened.
        let open = Cal.cal.date(bySettingHour: 9, minute: 15, second: 0, of: baseDay) ?? baseDay
        let pnlFrom = f.typed && f.baseDate < open ? baseDay : nextDay
        let key = Ledger.brokerKey(b.institution)
        let day36: TimeInterval = 36 * 3600

        struct Step {
            var date: Date
            var amount: Double
            var payout: Bool
        }
        var steps: [Step] = []

        // Money sent and paid back: Investments records that name this broker.
        var nearby: [Txn] = []
        for t in state.txns where t.date >= moneyFrom.addingTimeInterval(-day36) && t.category == Category.investments && !t.isDuplicate && !t.excluded {
            if let e = end, t.date > e.addingTimeInterval(day36) { continue }
            if Ledger.brokerKey(t.counterparty) == key { nearby.append(t) }
        }
        // A broker app's notice and the bank's own message for one transfer can come too far apart to have been
        // linked as one: the bank's is the record.
        func bankToldIt(_ t: Txn) -> Bool {
            nearby.contains { o in
                if !o.isPrimary || o.direction != t.direction { return false }
                return abs(o.amount - t.amount) < 0.01 && abs(o.date.timeIntervalSince(t.date)) <= day36
            }
        }
        for t in nearby where t.date >= moneyFrom {
            if let e = end, t.date > e { continue }
            if !t.isPrimary && bankToldIt(t) { continue }
            if t.direction == .debit { f.added += t.amount } else { f.paidOut += t.amount }
            f.transfers += 1
            steps.append(Step(date: t.date, amount: t.amount, payout: t.direction == .credit))
        }

        // Saved days. Days saved as "Other" belong to the one trading account that has no name in the pickers.
        var takesOther = false
        if !Ledger.namedBrokerKeys.contains(key) {
            takesOther = state.balances.values.filter { $0.kind == .broker && !Ledger.namedBrokerKeys.contains(Ledger.brokerKey($0.institution)) }.count == 1
        }
        func mine(_ d: TradeDay) -> Bool { (takesOther && d.broker == "Other") || Ledger.brokerKey(d.broker) == key }
        var saved = Set<Date>()
        for d in state.trades.values where d.date >= pnlFrom {
            // A day's result is in the balance once that day is over (or now, for today's).
            let dayEnd = Cal.addDays(1, to: d.date)
            if let e = end, dayEnd > e { continue }
            saved.insert(Cal.startOfDay(d.date))
            guard mine(d) else { continue }
            f.pnl += d.net
            f.days += 1
            steps.append(Step(date: dayEnd.addingTimeInterval(-1), amount: d.net, payout: false))
        }

        // In date order, a payout takes at most what the account holds at that moment.
        steps.sort { $0.date < $1.date }
        var running = f.base
        for s in steps {
            if s.payout {
                let take = min(s.amount, max(running, 0))
                if take < s.amount - 0.5 { f.short = true }
                running -= take
            } else {
                running += s.amount
            }
        }
        f.now = running

        // Turnover messages do not name the broker, so days without a saved P&L are only held against an account
        // that has days saved at all. Only today's figure needs it.
        if end == nil, f.days > 0 || state.trades.values.contains(where: { mine($0) }) {
            var traded = Set<Date>()
            for t in state.turnovers.values where t.date >= pnlFrom { traded.insert(Cal.startOfDay(t.date)) }
            f.missingDays = traded.subtracting(saved).count
        }
        return f
    }

    /// Brokers that have days of P&L saved but no account listed, by the name the days were saved under: their
    /// results are in no balance until an account is added.
    var brokersWithoutAccount: [String] {
        let brokers = state.balances.values.filter { $0.kind == .broker }.map { Ledger.brokerKey($0.institution) }
        let listed = Set(brokers)
        let hasUnnamed = brokers.contains { !Ledger.namedBrokerKeys.contains($0) }
        return Set(state.trades.values.map { $0.broker }).sorted().filter { name in
            name == "Other" ? !hasUnnamed : !listed.contains(Ledger.brokerKey(name))
        }
    }

    /// What the account holds now, or held on `date`: its last reported or typed balance, plus (for a trading
    /// account that follows) funds and P&L since. nil when the account's history starts after `date`.
    func value(_ b: AccountBalance, at date: Date? = nil) -> Double? {
        if b.kind == .broker && b.follow { return flow(b, upTo: date)?.now }
        guard let d = date else { return b.balance }
        return balance(b, at: d)
    }

    // MARK: Trading

    mutating func upsertTrade(_ d: TradeDay) {
        state.trades[d.id] = d
    }

    func trades(inMonth month: Date) -> [TradeDay] {
        state.trades.values.filter { Cal.sameMonth($0.date, month) }.sorted { $0.date < $1.date }
    }

    /// Trading days with exchange turnover but no P&L recorded.
    func missingTradeDays(inMonth month: Date) -> [Date] {
        let recorded = Set(state.trades.values.map { Cal.dayKey($0.date) })
        let days = Set(state.turnovers.values.filter { Cal.sameMonth($0.date, month) }.map { Cal.dayKey($0.date) })
        return days.subtracting(recorded).compactMap { Cal.fromDayKey($0) }.sorted()
    }

    // MARK: Net worth

    struct NetWorth {
        var bank: Double
        var broker: Double
        var assets: Double
        var liabilities: Double
        var net: Double { bank + broker + assets - liabilities }
        var totalAssets: Double { bank + broker + assets }
    }

    /// Today's net worth, or the one on `date` from each account's balance history (your own items count at their
    /// current value). Trading accounts that follow include funds and saved P&L since their last figure. A negative
    /// bank or broker balance (a debit balance at the broker) is money owed, not a smaller asset.
    func netWorth(asOf date: Date? = nil) -> NetWorth {
        var bank = 0.0, broker = 0.0, owed = 0.0
        for b in state.balances.values where b.includeInNetWorth {
            guard let v = value(b, at: date) else { continue }
            switch b.kind {
            case .savings, .wallet:
                if v >= 0 { bank += v } else { owed += -v }
            case .broker:
                if v >= 0 { broker += v } else { owed += -v }
            case .creditCard, .loan:
                owed += abs(v)
            }
        }
        let assets = state.manual.filter { !$0.kind.isLiability }.reduce(0) { $0 + $1.value }
        let liabilities = state.manual.filter { $0.kind.isLiability }.reduce(0) { $0 + $1.value } + owed
        return NetWorth(bank: bank, broker: broker, assets: assets, liabilities: liabilities)
    }

    /// The last known balance at or before `date` (nil when the account's history starts later).
    func balance(_ b: AccountBalance, at date: Date) -> Double? {
        if b.asOf <= date { return b.balance }
        return b.history.last(where: { $0.date <= date })?.balance
    }

    /// Net worth on the 1st of each month since the first balance message, and today.
    func netWorthHistory(now: Date = Date()) -> [NetWorthSnapshot] {
        let firsts = state.balances.values.flatMap { $0.history.map { $0.date } } + state.balances.values.map { $0.asOf }
        guard let earliest = firsts.min() else { return [] }
        var month = Cal.startOfMonth(Cal.addMonths(1, to: earliest))
        var out: [NetWorthSnapshot] = []
        while month <= now {
            let nw = netWorth(asOf: month)
            out.append(NetWorthSnapshot(date: month, assets: nw.totalAssets, liabilities: nw.liabilities))
            month = Cal.addMonths(1, to: month)
        }
        let today = netWorth()
        out.append(NetWorthSnapshot(date: now, assets: today.totalAssets, liabilities: today.liabilities))
        return out
    }

    /// One snapshot per month, taken on the first day the app runs in that month.
    mutating func snapshotIfNeeded(now: Date = Date()) {
        let month = Cal.startOfMonth(now)
        if state.snapshots.contains(where: { Cal.sameMonth($0.date, month) }) { return }
        let nw = netWorth()
        if nw.totalAssets == 0 && nw.liabilities == 0 { return }
        state.snapshots.append(NetWorthSnapshot(date: month, assets: nw.totalAssets, liabilities: nw.liabilities))
        state.snapshots.sort { $0.date < $1.date }
    }
}
