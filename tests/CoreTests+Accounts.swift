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

        // In date order: a payout that was cut does not eat the next deposit, and a loss after a payout shows as owed.
        var o = Ledger(state: LedgerState(), db: db)
        o.updateBalance(institution: "Groww", last4: nil, kind: .broker, amount: 1000, asOf: at(11, 21))
        o.state.txns = [move("o1", .credit, 5000, at(11, 24, 10, 0), "Groww"), move("o2", .debit, 100000, at(11, 25, 10, 0), "Groww")]
        let og = o.flow(o.state.balances["broker|Groww"]!)
        check(og?.now == 100000 && og?.short == true, "a payout cut to zero does not eat the next deposit (\(og?.now ?? -1))")
        o.updateBalance(institution: "Upstox", last4: nil, kind: .broker, amount: 100000, asOf: at(11, 21))
        o.state.txns.append(move("o3", .credit, 80000, at(11, 23, 10, 0), "Upstox"))
        o.upsertTrade(day(11, 24, "Upstox", -30000))
        let ou = o.flow(o.state.balances["broker|Upstox"]!)
        check(ou?.now == -10000 && ou?.short == false && o.netWorth().liabilities == 10000, "a loss after a payout leaves money owed (\(ou?.now ?? 0))")

        // One transfer told twice (the broker app's notice and the bank's message, too far apart to be linked) counts once.
        var rpt = Ledger(state: LedgerState(), db: db)
        rpt.updateBalance(institution: "Zerodha", last4: nil, kind: .broker, amount: 400000, asOf: at(11, 28))
        var notice = move("r1", .credit, 50000, at(12, 1, 20, 30), "Zerodha")
        notice.isPrimary = false
        var lone = move("r3", .debit, 7000, at(12, 3, 9, 0), "Zerodha")
        lone.isPrimary = false
        rpt.state.txns = [notice, move("r2", .credit, 50000, at(12, 2, 8, 10), "Zerodha"), lone]
        let rz = rpt.flow(rpt.state.balances["broker|Zerodha"]!)
        check(rz?.paidOut == 50000 && rz?.added == 7000 && rz?.now == 357000, "a transfer told twice counts once; one told only by the app still counts (\(rz?.now ?? 0))")

        // The exchange's figure for a day is the end of that day: it replaces a balance typed earlier that day, and
        // the same message read again later does not undo a newer typed figure.
        if case .brokerBalance(_, _, _, let stamp) = MessageParser.parse(msg("ZERODHABROKINGLTD on 14-03-2026 reported your Fund bal Rs.1000.000 & Securities bal 0.000. This excludes your Bank, DP & PMS bal with the broker-NSE", sender: "JX-NSESMS-S(smsft)")).first ?? .ignored("") {
            check(Cal.dayKey(stamp) == "2026-03-14" && Cal.hour(stamp) == 23, "the exchange's balance is stamped at the end of its day")
        } else {
            check(false, "the exchange's balance message parses")
        }
        var sd = Ledger(state: LedgerState(), db: db)
        sd.updateBalance(institution: "Dhan", last4: nil, kind: .broker, amount: 100000, asOf: at(11, 21, 23, 59))
        sd.editAccount(id: "broker|Dhan", nickname: nil, include: true, follow: true, typed: 300000, now: at(11, 30, 11, 0))
        sd.updateBalance(institution: "Dhan", last4: nil, kind: .broker, amount: 280000, asOf: at(11, 30, 23, 59))
        check(sd.state.balances["broker|Dhan"]?.balance == 280000 && sd.state.balances["broker|Dhan"]?.typed == false, "the exchange's figure for a day replaces one typed that morning")
        sd.editAccount(id: "broker|Dhan", nickname: nil, include: true, follow: true, typed: 290000, now: at(11, 30, 12, 0))
        sd.updateBalance(institution: "Dhan", last4: nil, kind: .broker, amount: 280000, asOf: at(11, 30, 23, 59))
        sd.updateBalance(institution: "Dhan", last4: nil, kind: .broker, amount: 280000, asOf: at(11, 30))
        let sdh = sd.state.balances["broker|Dhan"]
        check(sdh?.balance == 290000 && sdh?.typed == true && sdh?.history.count == 4, "the same message read again does not undo a figure typed since (\(sdh?.history.count ?? 0) points)")

        // A bank account added by hand becomes the account its first balance message names: one row, counted once.
        var ad = Ledger(state: LedgerState(), db: db)
        check(ad.addAccount(institution: "axis", last4: nil, kind: .savings, nickname: nil, amount: 40000, now: at(11, 20, 9, 0)) && ad.state.balances["axis|-"]?.handAdded == true,
              "a bank account added by hand")
        ad.updateBalance(institution: "Axis Bank", last4: "1111", kind: .savings, amount: 38000, asOf: at(11, 21, 23, 59))
        check(ad.state.balances.count == 1 && ad.state.balances["Axis Bank|1111"]?.balance == 38000 && ad.netWorth().bank == 38000,
              "the bank's message updates it instead of listing a second account (\(ad.state.balances.keys.sorted()))")
        ad.updateBalance(institution: "Axis Bank", last4: "2222", kind: .savings, amount: 5000, asOf: at(11, 22, 23, 59))
        check(ad.state.balances.count == 2 && ad.netWorth().bank == 43000, "a second account at the same bank stays a second account")
        check(!ad.addAccount(institution: "Axis bank", last4: nil, kind: .savings, nickname: nil, amount: 1, now: at(11, 23)), "a listed bank is not added again without digits")
        check(ad.addAccount(institution: "Axis", last4: "3333", kind: .savings, nickname: nil, amount: 700, now: at(11, 23)) && ad.state.balances["Axis|3333"] != nil,
              "another account at the bank can be added by its digits")

        // A broker outside the picker list: listed under the exchange's name, and days saved as "Other" are its days
        // while it is the only such account.
        var ot = Ledger(state: LedgerState(), db: db)
        check(ot.addAccount(institution: "hdfc securities", last4: nil, kind: .broker, nickname: nil, amount: 100000, now: at(11, 27, 18, 0))
              && ot.state.balances["broker|HDFC Securities"] != nil, "a broker typed by name is listed as the exchange names it")
        ot.upsertTrade(day(11, 30, "Other", 5000))
        check(ot.value(ot.state.balances["broker|HDFC Securities"]!) == 105000 && ot.brokersWithoutAccount.isEmpty, "days saved as Other are added to it")
        ot.updateBalance(institution: "HDFC Securities", last4: nil, kind: .broker, amount: 90000, asOf: at(12, 5, 23, 59))
        check(ot.state.balances.count == 1 && ot.value(ot.state.balances["broker|HDFC Securities"]!) == 90000, "the exchange's message is for the same account")
        _ = ot.addAccount(institution: "Sharekhan", last4: nil, kind: .broker, nickname: nil, amount: 20000, now: at(12, 6, 18, 0))
        ot.upsertTrade(day(12, 7, "Other", 1000))
        check(ot.value(ot.state.balances["broker|HDFC Securities"]!) == 90000 && ot.value(ot.state.balances["broker|Sharekhan"]!) == 20000,
              "with two such accounts an Other day is not guessed")
        var none = Ledger(state: LedgerState(), db: db)
        none.upsertTrade(day(12, 7, "Other", 1000))
        check(none.brokersWithoutAccount == ["Other"], "Other days with no such account ask for one")

        // A removed account stays removed when its old messages are read again; a newer message lists it again.
        var rm = Ledger(state: LedgerState(), db: db)
        rm.updateBalance(institution: "Test Bank", last4: "1234", kind: .savings, amount: 1000, asOf: at(11, 20, 23, 59))
        rm.removeAccount(id: "Test Bank|1234", now: at(11, 25, 10, 0))
        rm.updateBalance(institution: "Test Bank", last4: "1234", kind: .savings, amount: 1000, asOf: at(11, 20, 23, 59))
        check(rm.state.balances.isEmpty, "an old message read again does not bring a removed account back")
        let kept = try? JSONDecoder().decode(LedgerState.self, from: (try? JSONEncoder().encode(rm.state)) ?? Data())
        check(kept?.removedAccounts["Test Bank|1234"] == at(11, 25, 10, 0), "the removal is saved with the data")
        rm.updateBalance(institution: "Test Bank", last4: "1234", kind: .savings, amount: 900, asOf: at(11, 26, 23, 59))
        check(rm.state.balances["Test Bank|1234"]?.balance == 900 && rm.state.removedAccounts.isEmpty, "a newer message lists it again")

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
