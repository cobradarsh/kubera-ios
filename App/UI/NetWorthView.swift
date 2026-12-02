import SwiftUI
import Charts

struct NetWorthView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    /// One sheet for the whole screen (several .sheet modifiers on one view do not all present on iOS 16).
    @State private var sheet: WorthSheet?

    enum WorthSheet: Identifiable {
        case item(ManualItem)
        case account(AccountBalance)
        /// A new account, starting on that broker when given.
        case newAccount(String?)
        var id: String {
            switch self {
            case .item(let m): return "item:" + m.id
            case .account(let a): return "account:" + a.id
            case .newAccount(let b): return "new:" + (b ?? "")
            }
        }
    }

    private struct AccountRow: Identifiable {
        let account: AccountBalance
        let value: Double
        var id: String { account.id }
    }

    var body: some View {
        let nw = store.ledger.netWorth()
        let accounts = store.state.balances.values.map { AccountRow(account: $0, value: store.value(of: $0)) }.sorted { $0.value > $1.value }
        let unlisted = store.ledger.brokersWithoutAccount
        let assets = store.state.manual.filter { !$0.kind.isLiability }.sorted { $0.value > $1.value }
        let liabilities = store.state.manual.filter { $0.kind.isLiability }.sorted { $0.value > $1.value }
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    MantraHeader()
                    VStack(spacing: 6) {
                        Text("My Net Worth").font(.caption).foregroundColor(Theme.dim)
                        Text(Money.format(nw.net, paise: false))
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.goldGradient)
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text("\(Money.compact(nw.totalAssets)) owned − \(Money.compact(nw.liabilities)) owed").font(.footnote).foregroundColor(Theme.dim)
                        if let change = monthChange(nw.net) {
                            Text("\(Money.signed(change)) since the 1st").font(.footnote.weight(.semibold)).foregroundColor(Theme.pnl(change))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .card(padding: 18)

                    breakdown(nw)
                    history(nw)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            SectionTitle(title: "Accounts", trailing: "tap one to change it")
                            Button { sheet = .newAccount(nil) } label: {
                                Image(systemName: "plus.circle.fill").font(.title3).foregroundColor(Theme.gold)
                            }
                        }
                        if accounts.isEmpty {
                            Text("Bank balances appear after the first balance SMS, and trading accounts after NSE's fund-balance SMS. Tap + to add one yourself.")
                                .font(.footnote).foregroundColor(Theme.dim)
                        }
                        ForEach(accounts) { row in
                            Button { sheet = .account(row.account) } label: { accountRow(row.account, value: row.value) }
                                .buttonStyle(.plain)
                        }
                        ForEach(unlisted, id: \.self) { name in
                            Button { sheet = .newAccount(name) } label: {
                                HStack {
                                    Image(systemName: "plus.circle").foregroundColor(Theme.gold).frame(width: 24)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(name).font(.subheadline)
                                        Text("P&L is saved for it but no balance: add one to count it").font(.caption2).foregroundColor(Theme.faint)
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .card()

                    itemSection("Assets", items: assets, addKind: .stocks)
                    itemSection("Liabilities", items: liabilities, addKind: .loan)
                    if !store.state.loans.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            SectionTitle(title: "Loan EMIs seen in SMS")
                            ForEach(Array(store.state.loans.values), id: \.lender) { l in
                                HStack {
                                    Text(l.lender).font(.subheadline)
                                    Spacer()
                                    Text("\(Money.format(l.emi, paise: false))/month · next \(Cal.dayMonthFormatter.string(from: l.nextDue))").font(.caption).foregroundColor(Theme.dim)
                                }
                            }
                            Text("Add the outstanding amount under Liabilities to count it.").font(.caption2).foregroundColor(Theme.faint)
                        }
                        .card()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 30)
            }
            .kuberaScreen()
            .navigationTitle("Net Worth")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { s in
                switch s {
                case .item(let m): ManualItemEditor(item: m)
                case .account(let a): BalanceEditor(account: a, shown: store.value(of: a))
                case .newAccount(let broker): AccountAdder(broker: broker)
                }
            }
            .onReceive(router.$diagAccount) { id in
                guard let id = id else { return }
                router.diagAccount = nil
                if let a = store.state.balances[id] { sheet = .account(a) } else { sheet = .newAccount(id == "new" ? nil : id) }
            }
        }
    }

    private func accountRow(_ a: AccountBalance, value: Double) -> some View {
        HStack {
            Image(systemName: a.kind == .broker ? "chart.bar.fill" : "building.columns.fill").foregroundColor(Theme.gold).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(a.title).font(.subheadline)
                Text("\(a.kind.label) · \(store.note(for: a))").font(.caption2).foregroundColor(Theme.faint)
            }
            Spacer()
            Text(Money.format(value, paise: false)).font(.subheadline.weight(.semibold)).monospacedDigit()
                .strikethrough(!a.includeInNetWorth)
            Image(systemName: "chevron.right").font(.caption2).foregroundColor(Theme.faint)
        }
        .contentShape(Rectangle())
    }

    /// Change since the 1st, from the balance history (nil before the first full month of history).
    private func monthChange(_ now: Double) -> Double? {
        let first = Cal.startOfMonth(Date())
        guard let s = store.ledger.netWorthHistory().first(where: { Cal.sameDay($0.date, first) }) else { return nil }
        return now - s.net
    }

    private func breakdown(_ nw: Ledger.NetWorth) -> some View {
        var parts: [(String, Double, Color)] = [
            ("Bank", nw.bank, Color(hex: "#29B6F6")),
            ("Trading accounts", nw.broker, Theme.gold),
        ]
        var byKind: [AssetKind: Double] = [:]
        for m in store.state.manual where !m.kind.isLiability { byKind[m.kind, default: 0] += m.value }
        let palette = ["#66BB6A", "#AB47BC", "#FF7043", "#FFCA28", "#8D6E63", "#26C6DA", "#EC407A", "#9CCC65", "#7E57C2", "#BDBDBD"]
        for (i, kv) in byKind.sorted(by: { $0.value > $1.value }).enumerated() {
            parts.append((kv.key.label, kv.value, Color(hex: palette[i % palette.count])))
        }
        let shown = parts.filter { $0.1 > 0 }
        let slices = shown.map { DonutSlice(id: $0.0, value: $0.1, color: $0.2, label: $0.0) }
        let total = shown.reduce(0) { $0 + $1.1 }
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "What you own")
            if slices.isEmpty {
                Text("Nothing yet: balances come in from SMS; add accounts, investments, gold, property or deposits below.").font(.footnote).foregroundColor(Theme.dim)
            } else {
                DonutChart(slices: slices) {
                    VStack(spacing: 2) {
                        Text(Money.compact(total)).font(.system(.title3, design: .rounded).weight(.bold)).foregroundStyle(Theme.goldGradient)
                        Text("assets").font(.caption2).foregroundColor(Theme.dim)
                    }
                }
                .frame(height: 180)
                ForEach(slices) { s in LegendRow(color: s.color, label: s.label, value: Money.compact(s.value), share: total > 0 ? s.value / total : nil) }
            }
        }
        .card()
    }

    private func history(_ nw: Ledger.NetWorth) -> some View {
        struct P: Identifiable { var id: String; var date: Date; var value: Double }
        let points = store.ledger.netWorthHistory().enumerated().map { i, s in P(id: "\(i)", date: s.date, value: s.net) }
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Over time", trailing: "on the 1st of each month, and today")
            Text("Balances as they were reported or typed on each date, trading accounts with funds and saved P&L since; your own items at today's value.")
                .font(.caption2).foregroundColor(Theme.faint)
            if points.count < 2 {
                Text("The line starts once there is a full month of balance messages.").font(.footnote).foregroundColor(Theme.dim)
            } else {
                Chart(points) { p in
                    LineMark(x: .value("Date", p.date), y: .value("Net worth", p.value))
                        .foregroundStyle(Theme.gold).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.5))
                    PointMark(x: .value("Date", p.date), y: .value("Net worth", p.value)).foregroundStyle(Theme.goldLight).symbolSize(25)
                }
                .chartYAxis { AxisMarks { v in AxisGridLine().foregroundStyle(Theme.stroke); AxisValueLabel { Text(Money.compact(v.as(Double.self) ?? 0)) } } }
                .frame(height: 180)
            }
        }
        .card()
    }

    private func itemSection(_ title: String, items: [ManualItem], addKind: AssetKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle(title: title, trailing: Money.compact(items.reduce(0) { $0 + $1.value }))
                Button { sheet = .item(ManualItem(name: "", kind: addKind, value: 0)) } label: {
                    Image(systemName: "plus.circle.fill").font(.title3).foregroundColor(Theme.gold)
                }
            }
            if items.isEmpty {
                Text(title == "Assets" ? "Stocks, mutual funds, FDs, gold, PF, property…" : "Loans, credit card dues, money owed…")
                    .font(.footnote).foregroundColor(Theme.dim)
            }
            ForEach(items) { m in
                Button { sheet = .item(m) } label: {
                    HStack {
                        Image(systemName: m.kind.symbol).foregroundColor(m.kind.isLiability ? Theme.loss : Theme.gold).frame(width: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.name).font(.subheadline)
                            Text(m.kind.label + " · updated " + Cal.dayMonthFormatter.string(from: m.updated)).font(.caption2).foregroundColor(Theme.faint)
                        }
                        Spacer()
                        Text(Money.format(m.value, paise: false)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }
}

struct ManualItemEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let original: ManualItem
    @State private var name: String
    @State private var kind: AssetKind
    @State private var value: String
    @State private var note: String

    init(item: ManualItem) {
        original = item
        _name = State(initialValue: item.name)
        _kind = State(initialValue: item.kind)
        _value = State(initialValue: item.value == 0 ? "" : String(format: "%.0f", item.value))
        _note = State(initialValue: item.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g. HDFC FD, Gold coins, Home loan)", text: $name)
                    Picker("Type", selection: $kind) {
                        ForEach(AssetKind.allCases) { k in Label(k.label, systemImage: k.symbol).tag(k) }
                    }
                    TextField("Value ₹", text: $value).keyboardType(.decimalPad)
                    TextField("Note", text: $note)
                } footer: {
                    Text(kind.isLiability ? "Counted as money you owe." : "Counted as money you own.")
                }
                Section {
                    Button("Save") {
                        var m = original
                        m.name = name.trimmed.isEmpty ? kind.label : name.trimmed
                        m.kind = kind
                        m.value = abs(Money.parse(value) ?? 0)
                        m.note = note.trimmed.isEmpty ? nil : note
                        m.updated = Date()
                        store.saveManual(m)
                        dismiss()
                    }
                    .disabled(Money.parse(value) == nil)
                    if store.state.manual.contains(where: { $0.id == original.id }) {
                        Button("Delete", role: .destructive) { store.deleteManual(original); dismiss() }
                    }
                }
            }
            .kuberaScreen()
            .navigationTitle(original.name.isEmpty ? "Add" : original.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// A bank or trading account: its balance can be typed, and a trading account can keep itself current.
struct BalanceEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let original: AccountBalance
    /// The figure the list showed (for a trading account that follows: with funds and P&L).
    let shown: Double
    @State private var amount: String
    @State private var nickname: String
    @State private var include: Bool
    @State private var follow: Bool
    @State private var confirmRemove = false

    init(account: AccountBalance, shown: Double) {
        original = account
        self.shown = shown
        _amount = State(initialValue: BalanceEditor.plain(shown))
        _nickname = State(initialValue: account.nickname ?? "")
        _include = State(initialValue: account.includeInNetWorth)
        _follow = State(initialValue: account.follow)
    }

    /// "250000.50", "250000": a figure as it is typed.
    static func plain(_ v: Double) -> String {
        let s = String(format: "%.2f", v)
        return s.hasSuffix(".00") ? String(s.dropLast(3)) : s
    }

    private var isBroker: Bool { original.kind == .broker }
    private var parsed: Double? { Money.parseTyped(amount) }
    /// The typed figure, when it is not the one the screen opened with.
    private var typed: Double? {
        guard let v = parsed, abs(v - shown) >= 0.005 else { return nil }
        return v
    }

    /// What the figure is made of when it follows (as saved, whatever the switch says now).
    private var flow: Ledger.Flow? {
        guard var b = store.state.balances[original.id] else { return nil }
        b.follow = true
        return store.ledger.flow(b)
    }

    private var source: String {
        if original.typed { return "Typed by you on " + Cal.fullFormatter.string(from: original.asOf) }
        return "From a message, as of " + Cal.dayMonthFormatter.string(from: original.asOf) + " " + String(Cal.year(original.asOf))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Balance ₹")
                        TextField("Amount", text: $amount)
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled(true)
                            .textInputAutocapitalization(.never)
                            .multilineTextAlignment(.trailing)
                            .font(.body.weight(.semibold))
                    }
                    if let v = parsed {
                        if typed != nil {
                            Text("Saves as " + Money.format(v) + ", as of now").font(.footnote).foregroundColor(Theme.gold)
                        }
                    } else {
                        Text("Type a number, for example 250000 or 2.5L").font(.footnote).foregroundColor(.orange)
                    }
                } footer: {
                    Text(isBroker
                         ? "Type what the broker's app shows now, for example 250000 or 2.5L."
                         : "Type what the bank shows now. The bank's next balance message replaces it.")
                }
                if isBroker {
                    Section {
                        Toggle("Follow funds and P&L", isOn: $follow).tint(Theme.gold)
                        if follow {
                            if typed != nil {
                                Text("Starts again from the figure you typed.").font(.footnote).foregroundColor(Theme.dim)
                            } else if let f = flow {
                                line(f.typed ? "Typed on " + Cal.dayMonthFormatter.string(from: f.baseDate) : "Reported for " + Cal.dayMonthFormatter.string(from: f.baseDate),
                                     Money.format(f.base))
                                if f.added != 0 { line("Sent to the broker since", Money.signed(f.added)) }
                                if f.paidOut != 0 { line("Paid back to you since", Money.signed(-f.paidOut)) }
                                if f.days > 0 { line("P&L saved since (\(f.days) day\(f.days == 1 ? "" : "s"))", Money.signed(f.pnl)) }
                                line("Now", Money.format(f.now), strong: true)
                                if f.short {
                                    Text("More was paid back than these figures hold, so a day's P&L is missing. The payouts count only down to zero.")
                                        .font(.footnote).foregroundColor(.orange)
                                }
                                if f.missingDays > 0 {
                                    Text("\(f.missingDays) traded day\(f.missingDays == 1 ? " has" : "s have") no P&L saved since then, so \(f.missingDays == 1 ? "it is" : "they are") not in this figure.")
                                        .font(.footnote).foregroundColor(.orange)
                                }
                            }
                        }
                    } footer: {
                        Text("Kubera starts from the balance above, adds money you send to this broker, takes off what it pays back and adds each day's saved P&L less charges. Type the balance again whenever it drifts. NSE's fund-balance SMS also resets it.")
                    }
                }
                Section {
                    TextField("Nickname", text: $nickname)
                    Toggle("Count in net worth", isOn: $include).tint(Theme.gold)
                    Text(source).font(.footnote).foregroundColor(Theme.dim)
                }
                if original.history.count > 1 {
                    Section("History") {
                        Chart(original.history.suffix(90), id: \.date) { p in
                            LineMark(x: .value("Date", p.date), y: .value("Balance", p.balance)).foregroundStyle(Theme.gold)
                        }
                        .chartYAxis { AxisMarks { v in AxisValueLabel { Text(Money.compact(v.as(Double.self) ?? 0)) } } }
                        .frame(height: 160)
                    }
                }
                Section {
                    Button("Remove this account", role: .destructive) { confirmRemove = true }
                } footer: {
                    Text("A later balance message for this account lists it again.")
                }
            }
            .kuberaScreen()
            .navigationTitle(original.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(parsed == nil) }
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .confirmationDialog("Remove \(original.title)?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { store.removeAccount(original.id); dismiss() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its balance and history leave Kubera. Your payments and saved P&L stay.")
            }
        }
    }

    private func line(_ label: String, _ value: String, strong: Bool = false) -> some View {
        HStack {
            Text(label).font(strong ? .subheadline.weight(.semibold) : .subheadline)
            Spacer()
            Text(value).font(strong ? .subheadline.weight(.semibold) : .subheadline).monospacedDigit()
                .foregroundColor(strong ? Theme.gold : Theme.text)
        }
    }

    private func save() {
        var figure = typed
        // Switching the follow off keeps the figure that was on screen.
        if figure == nil, isBroker, original.follow, !follow, abs(shown - original.balance) >= 0.005 { figure = shown }
        let name = nickname.trimmed
        store.editAccount(id: original.id, nickname: name.isEmpty ? nil : name, include: include, follow: follow, typed: figure)
        Haptic.success()
        dismiss()
    }
}

/// A bank or trading account added by hand (no balance message has listed it).
struct AccountAdder: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let preset: String?
    @State private var kind: AccountKind = .broker
    @State private var broker: String
    @State private var otherBroker = ""
    @State private var bank = ""
    @State private var digits = ""
    @State private var amount = ""

    init(broker: String?) {
        preset = broker
        _broker = State(initialValue: broker.flatMap { Brokers.all.contains($0) ? $0 : nil } ?? "Kite")
    }

    private var institution: String {
        if kind == .broker { return broker == "Other" ? otherBroker.trimmed : Ledger.brokerInstitution(broker) }
        return bank.trimmed
    }
    private var last4: String? { kind == .broker || digits.isEmpty ? nil : digits }
    private var digitsOK: Bool { digits.isEmpty || (digits.count >= 3 && digits.count <= 6 && digits.allSatisfy { $0.isASCII && $0.isNumber }) }
    /// The account already listed under that name, if any.
    private var listed: AccountBalance? {
        guard !institution.isEmpty else { return nil }
        if kind == .broker {
            let key = Ledger.brokerKey(institution)
            return store.state.balances.values.first { $0.kind == .broker && Ledger.brokerKey($0.institution) == key }
        }
        return store.state.balances[Ledger.accountID(institution: institution, last4: last4, kind: kind)]
    }
    private var valid: Bool { !institution.isEmpty && listed == nil && digitsOK && Money.parseTyped(amount) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $kind) {
                        Text("Trading account").tag(AccountKind.broker)
                        Text("Bank account").tag(AccountKind.savings)
                    }
                    .pickerStyle(.segmented)
                    if kind == .broker {
                        Picker("Broker", selection: $broker) {
                            ForEach(Brokers.all, id: \.self) { Text($0).tag($0) }
                        }
                        if broker == "Other" { TextField("Broker's name", text: $otherBroker) }
                    } else {
                        TextField("Bank's name, for example SBI", text: $bank)
                        TextField("Last 4 digits of the account (optional)", text: $digits).keyboardType(.numberPad)
                    }
                    HStack {
                        Text("Balance ₹")
                        TextField("250000 or 2.5L", text: $amount)
                            .keyboardType(.numbersAndPunctuation)
                            .autocorrectionDisabled(true)
                            .textInputAutocapitalization(.never)
                            .multilineTextAlignment(.trailing)
                    }
                    if let v = Money.parseTyped(amount) {
                        Text("Saves as " + Money.format(v)).font(.footnote).foregroundColor(Theme.gold)
                    }
                    if let a = listed {
                        Text("\(a.title) is already listed: tap it in the list to change its balance.").font(.footnote).foregroundColor(.orange)
                    } else if !digitsOK {
                        Text("Use the last 3 to 6 digits, or leave it empty.").font(.footnote).foregroundColor(.orange)
                    }
                } footer: {
                    Text(kind == .broker
                         ? "Kubera then keeps it current: it adds money you send to the broker, takes off what it pays back and adds each day's saved P&L."
                         : "A balance message from this bank for the same account then updates it.")
                }
                Section {
                    Button("Add") { add() }.disabled(!valid)
                }
            }
            .kuberaScreen()
            .navigationTitle("Add an account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear {
                // Start on the first broker that is not listed yet.
                guard preset == nil else { return }
                let have = Set(store.state.balances.values.filter { $0.kind == .broker }.map { Ledger.brokerKey($0.institution) })
                if let first = Brokers.all.first(where: { $0 != "Other" && !have.contains(Ledger.brokerKey(Ledger.brokerInstitution($0))) }) { broker = first }
            }
        }
    }

    private func add() {
        guard let v = Money.parseTyped(amount) else { return }
        // Listed under the name the exchange uses ("Zerodha"), shown under the one you picked ("Kite").
        let nick = kind == .broker && broker != "Other" && broker != institution ? broker : nil
        if store.addAccount(institution: institution, last4: last4, kind: kind, nickname: nick, amount: v) {
            Haptic.success()
            dismiss()
        }
    }
}
