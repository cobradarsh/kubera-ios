import Foundation

// Synthetic data only: never put real messages, names, amounts or accounts here.

extension CoreTests {
    static func accountTests() {
        print("\n# accounts: typed balances, trading accounts that follow funds and P&L")
        let db = MerchantDB(entries: [])
        func at(_ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, year: Int = 2026) -> Date { Cal.make(year, m, d, h, min)! }
        func move(_ id: String, _ dir: TxnDirection, _ amount: Double, _ date: Date, _ name: String, category: String = Category.investments) -> Txn {
            var t = Txn(id: id, date: date, amount: amount, direction: dir)
            t.category = category
            t.counterparty = name
            return t
        }
        func day(_ m: Int, _ d: Int, _ broker: String, _ pnl: Double, charges: Double? = nil) -> TradeDay {
            var t = TradeDay(id: TradeDay.key(at(m, d), broker), date: at(m, d), broker: broker, pnl: pnl)
            t.charges = charges
            return t
        }

        // Amounts as people type them.
        check(Money.parseTyped("2,50,000") == 250000 && Money.parseTyped("250000.50") == 250000.5, "typed amount with commas and paise")
        check(Money.parseTyped("2.5L") == 250000 && Money.parseTyped("2.5 lakh") == 250000 && Money.parseTyped("2.5 Lakhs") == 250000 && Money.parseTyped("2.5 lac") == 250000,
              "2.5L, 2.5 lakh, 2.5 lac")
        check(Money.parseTyped("₹2 cr") == 20000000 && Money.parseTyped("50k") == 50000 && Money.parseTyped("Rs. 1,200") == 1200, "crore, thousand, Rs.")
        check(Money.parseTyped("-1234.56") == -1234.56 && Money.parseTyped("₹-500") == -500 && Money.parseTyped("−250") == -250, "a debit balance")
        check(Money.parseTyped("") == nil && Money.parseTyped("abc") == nil && Money.parseTyped("1e5") == nil && Money.parseTyped("nan") == nil
              && Money.parseTyped("4.5.1") == nil && Money.parseTyped("L") == nil, "what is not an amount")

        // A bank balance you type holds until a newer message.
        var bank = Ledger(state: LedgerState(), db: db)
        bank.updateBalance(institution: "Test Bank", last4: "1234", kind: .savings, amount: 40000, asOf: at(11, 20, 23, 59))
        bank.editAccount(id: "Test Bank|1234", nickname: "Main", include: true, follow: true, typed: 55000, now: at(11, 21, 10, 0))
        var b = bank.state.balances["Test Bank|1234"]
        check(b?.balance == 55000 && b?.typed == true && b?.nickname == "Main" && b?.history.count == 2 && bank.netWorth().bank == 55000, "a typed bank balance is the balance")
        bank.updateBalance(institution: "Test Bank", last4: "1234", kind: .savings, amount: 41000, asOf: at(11, 21, 9, 0))
        check(bank.state.balances["Test Bank|1234"]?.balance == 55000, "an older message does not undo what you typed")
        bank.updateBalance(institution: "Test Bank", last4: "1234", kind: .savings, amount: 61000, asOf: at(11, 21, 12, 0))
        b = bank.state.balances["Test Bank|1234"]
        check(b?.balance == 61000 && b?.typed == false && b?.nickname == "Main", "a newer message replaces it and keeps the nickname")
        bank.editAccount(id: "Test Bank|1234", nickname: nil, include: false, follow: true, typed: nil, now: at(11, 22))
        check(bank.state.balances["Test Bank|1234"]?.balance == 61000 && bank.netWorth().bank == 0, "settings alone do not change the balance")

        // A trading account: the exchange's figure for Saturday 21 Nov, then money and P&L.
        var l = Ledger(state: LedgerState(), db: db)
        l.updateBalance(institution: "Dhan", last4: nil, kind: .broker, amount: 200000, asOf: at(11, 21))
        var dup = move("f4", .debit, 20000, at(11, 24, 10, 5), "Dhan")
        dup.duplicateOf = "f1"
        var left = move("f7", .debit, 9000, at(11, 25, 10, 0), "Dhan")
        left.excluded = true
        l.state.txns = [
            move("f1", .debit, 150000, at(11, 24, 10, 0), "Dhan"),                  // sent to the broker
            move("f2", .credit, 50000, at(11, 25, 14, 0), "Dhan"),                  // paid back
            move("f3", .debit, 10000, at(11, 21, 11, 0), "Dhan"),                   // the day of the reported balance: already in it
            dup, left,
            move("f5", .debit, 5000, at(11, 25, 11, 0), "Dhan", category: "shopping"),
            move("f6", .debit, 7000, at(11, 25, 12, 0), "Zerodha"),                 // another broker
            move("f8", .debit, 3000, at(11, 26, 9, 0), "MONEYLICIOUS SECURITIES PVT LTD"),   // the broker's company name
        ]
        for t in [day(11, 20, "Dhan", 1000), day(11, 21, "Dhan", 2000), day(11, 26, "Dhan", -80000, charges: 500), day(11, 27, "Dhan", 20000),
                  day(11, 26, "Kite", 9000)] {
            l.upsertTrade(t)
        }
        for d in [at(11, 20), at(11, 24), at(11, 26)] {
            let t = Turnover(date: d, exchange: "NSE", segment: "FO", value: 100000)
            l.state.turnovers[t.id] = t
        }
        let dhan = l.state.balances["broker|Dhan"]!
        let f = l.flow(dhan)
        check(f?.base == 200000 && f?.typed == false && f?.added == 153000 && f?.paidOut == 50000 && f?.transfers == 3,
              "funds sent and paid back since the reported day (added \(f?.added ?? -1), paid out \(f?.paidOut ?? -1), \(f?.transfers ?? -1) transfers)")
        check(f?.pnl == -60500 && f?.days == 2, "saved P&L less charges, from the day after the reported one (\(f?.pnl ?? 0), \(f?.days ?? -1) days)")
        check(f?.now == 242500 && f?.short == false && l.value(dhan) == 242500 && l.netWorth().broker == 242500, "the account's figure and net worth (\(f?.now ?? 0))")
        check(f?.missingDays == 1, "a traded day with no P&L saved is counted as missing (\(f?.missingDays ?? -1))")
        check(l.value(dhan, at: at(11, 25)) == 350000, "on a past date: only what had happened by then (\(l.value(dhan, at: at(11, 25)) ?? 0))")
        check(l.value(dhan, at: at(11, 20)) == nil, "no figure before the account's first balance")
        check(l.brokersWithoutAccount == ["Kite"], "a broker with saved P&L and no account (\(l.brokersWithoutAccount))")

        // You type the balance on 2 Dec after the close: it holds, and later money and P&L add to it.
        l.editAccount(id: "broker|Dhan", nickname: nil, include: true, follow: true, typed: 300000, now: at(12, 2, 18, 0))
        l.upsertTrade(day(12, 2, "Dhan", 10000))
        check(l.value(l.state.balances["broker|Dhan"]!) == 300000 && l.flow(l.state.balances["broker|Dhan"]!)?.typed == true,
              "a typed balance starts again from there; the same day's P&L is already in it")
        l.upsertTrade(day(12, 3, "Dhan", 5000))
        l.state.txns.append(move("f9", .debit, 100000, at(12, 2, 19, 0), "Dhan"))
        l.state.txns.append(move("f10", .debit, 40000, at(12, 2, 17, 0), "Dhan"))   // before it was typed
        check(l.value(l.state.balances["broker|Dhan"]!) == 405000, "money sent after typing and the next day's P&L add to it (\(l.value(l.state.balances["broker|Dhan"]!) ?? 0))")
        check(l.value(l.state.balances["broker|Dhan"]!, at: at(12, 1)) == 242500, "the 1st of the month still comes from the earlier figure (\(l.value(l.state.balances["broker|Dhan"]!, at: at(12, 1)) ?? 0))")
        // Follow switched off: just the figure.
        l.editAccount(id: "broker|Dhan", nickname: nil, include: true, follow: false, typed: nil)
        check(l.value(l.state.balances["broker|Dhan"]!) == 300000 && l.flow(l.state.balances["broker|Dhan"]!) == nil && l.netWorth().broker == 300000, "follow off: the balance as typed")
        l.editAccount(id: "broker|Dhan", nickname: nil, include: true, follow: true, typed: nil)
        // The exchange's next figure takes over.
        l.updateBalance(institution: "Dhan", last4: nil, kind: .broker, amount: 500000, asOf: at(12, 5))
        check(l.value(l.state.balances["broker|Dhan"]!) == 500000 && l.state.balances["broker|Dhan"]?.typed == false, "a newer exchange figure replaces the typed one")

        // An account added by hand, under the trading name; typed before the market opens.
        check(l.addAccount(institution: Ledger.brokerInstitution("Kite"), last4: nil, kind: .broker, nickname: "Kite", amount: 100000, now: at(11, 27, 8, 30)),
              "a trading account added by hand")
        check(!l.addAccount(institution: "Zerodha", last4: nil, kind: .broker, nickname: nil, amount: 1, now: at(11, 27, 9, 0)), "the same account is not added twice")
        l.upsertTrade(day(11, 27, "Kite", 7000))
        l.state.txns.append(move("z1", .debit, 50000, at(11, 27, 8, 0), "Zerodha"))    // before it was typed
        l.state.txns.append(move("z2", .debit, 20000, at(11, 27, 9, 0), "Zerodha"))
        let kite = l.state.balances["broker|Zerodha"]!
        check(kite.title == "Kite" && l.value(kite) == 127000, "typed before the open: that day's P&L and later money count; \"Kite\" is the Zerodha account (\(l.value(kite) ?? 0))")
        check(l.brokersWithoutAccount.isEmpty, "every broker with P&L has an account now")
        l.upsertTrade(day(11, 30, "Upstox", 100))
        check(l.brokersWithoutAccount == ["Upstox"], "a new broker's P&L asks for an account")
        l.removeAccount(id: "broker|Zerodha")
        check(l.state.balances["broker|Zerodha"] == nil && l.brokersWithoutAccount.contains("Kite"), "an account can be removed")

        // A broker cannot pay out more than the account holds.
        var p = Ledger(state: LedgerState(), db: db)
        p.updateBalance(institution: "Groww", last4: nil, kind: .broker, amount: 1000, asOf: at(11, 21))
        p.updateBalance(institution: "Kotak Securities", last4: nil, kind: .broker, amount: -2000, asOf: at(11, 21))
        p.state.txns = [move("p1", .credit, 5000, at(11, 24, 10, 0), "Groww"), move("p2", .credit, 500, at(11, 24, 10, 0), "Kotak Securities")]
        let g = p.flow(p.state.balances["broker|Groww"]!)
        check(g?.now == 0 && g?.short == true && g?.missingDays == 0, "payouts count only down to zero when a day's P&L is missing")
        check(p.value(p.state.balances["broker|Kotak Securities"]!) == -2000 && p.netWorth().liabilities == 2000 && p.netWorth().broker == 0,
              "a debit balance stays a debit")
        p.upsertTrade(day(11, 23, "Kotak Neo", 3000))
        check(p.value(p.state.balances["broker|Kotak Securities"]!) == 500, "\"Kotak Neo\" days belong to the Kotak Securities account (\(p.value(p.state.balances["broker|Kotak Securities"]!) ?? 0))")

        // Files saved before balances could be typed.
        let json = """
        {"balances":{"broker|Dhan":{"id":"broker|Dhan","institution":"Dhan","kind":"broker","balance":100,"asOf":0,
                                    "history":[{"date":0,"balance":100}]}}}
        """
        if let st = try? JSONDecoder().decode(LedgerState.self, from: Data(json.utf8)), let old = st.balances["broker|Dhan"] {
            check(old.typed == false && old.follow == true && old.history.first?.typed == nil && st.droppedOnLoad == 0, "an older file's account follows and is not typed")
            let again = try? JSONDecoder().decode(LedgerState.self, from: (try? JSONEncoder().encode(st)) ?? Data())
            check(again?.balances["broker|Dhan"]?.follow == true, "saved again and read back")
        } else {
            check(false, "an older file's account decodes")
        }
    }
}
