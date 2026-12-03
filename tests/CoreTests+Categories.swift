import Foundation

// Synthetic data only: never put real messages, names, amounts or accounts here.

extension CoreTests {
    static func categoryEditTests() {
        print("\n# your own categories")
        var l = Ledger(state: LedgerState(), db: MerchantDB(entries: []))
        let day = Cal.make(2026, 12, 3, 12, 0)!

        // Adding.
        let pets = l.addCategory(name: "  Pets ", symbol: "pawprint.fill", colorHex: "#26A69A", kind: .expense)
        check(pets?.id == "custom.pets" && pets?.name == "Pets" && pets?.builtIn == false && l.categories.contains { $0.id == "custom.pets" },
              "a new category gets a tidy name and its own id (\(pets?.id ?? "nil"))")
        check(l.addCategory(name: "pets", symbol: "tag.fill", colorHex: "#BDBDBD", kind: .expense) == nil
              && l.addCategory(name: "PETS  ", symbol: "tag.fill", colorHex: "#BDBDBD", kind: .expense) == nil, "the same name twice is refused, whatever the capitals")
        check(l.addCategory(name: "food & dining", symbol: "tag.fill", colorHex: "#BDBDBD", kind: .expense) == nil, "a built-in category's name is refused")
        check(l.addCategory(name: "   ", symbol: "tag.fill", colorHex: "#BDBDBD", kind: .expense) == nil, "an empty name is refused")
        let kids = l.addCategory(name: "Kids  School", symbol: "graduationcap.fill", colorHex: "#5C6BC0", kind: .expense)
        check(kids?.id == "custom.kids-school" && kids?.name == "Kids School", "words are joined in the id, extra spaces go")
        let a = l.addCategory(name: "🐶", symbol: "tag.fill", colorHex: "#BDBDBD", kind: .expense)
        let b = l.addCategory(name: "🐱", symbol: "tag.fill", colorHex: "#BDBDBD", kind: .expense)
        check(a?.id == "custom.c" && b?.id == "custom.c-2", "names with no letters still get different ids (\(a?.id ?? "nil"), \(b?.id ?? "nil"))")
        let side = l.addCategory(name: "Side business", symbol: "briefcase.fill", colorHex: "#D4AF37", kind: .income)
        check(side?.kind == .income && l.categoryKinds["custom.side-business"] == .income, "a category of yours can count as income")

        // Changing.
        if var p = pets {
            p.name = "Pet care"
            p.symbol = "heart.fill"
            p.colorHex = "#E91E63"
            check(l.updateCategory(p) && l.categories.first { $0.id == "custom.pets" }?.name == "Pet care", "renamed; the id stays")
            p.name = "groceries"
            check(!l.updateCategory(p) && l.categories.first { $0.id == "custom.pets" }?.name == "Pet care", "a rename to a name another category has is refused")
            p.name = "PET CARE"
            check(l.updateCategory(p), "changing only the capitals of its own name is fine")
        }
        var food = Category.builtIns.first { $0.id == "food" }!
        food.name = "Eating out"
        check(!l.updateCategory(food) && l.categories.first { $0.id == "food" }?.name == "Food & Dining", "built-in categories cannot be changed")

        // Deleting: payments, rules, bill notices and the budget move with it.
        // Payee names with no shop words, so sorting again cannot file them by itself.
        func txn(_ id: String, _ cat: String, source: CategorySource = .user, dup: String? = nil, suggestion: String? = nil,
                 name: String = "XYZZY ZETA") -> Txn {
            var t = Txn(id: id, date: day, amount: 100, direction: .debit)
            t.category = cat
            t.categorySource = source
            t.duplicateOf = dup
            t.suggestion = suggestion
            t.counterparty = name
            t.counterpartyKey = "name:" + name.lowercased()
            return t
        }
        l.state.txns = [txn("t1", "custom.pets"), txn("t2", "custom.pets", source: .rule), txn("t3", "custom.pets", dup: "t1"),
                        txn("t4", "food"), txn("t5", Category.uncategorized, source: .none, suggestion: "custom.pets")]
        l.state.rules["name:xyzzy zeta"] = Rule(key: "name:xyzzy zeta", category: "custom.pets", label: "Xyzzy")
        l.state.rules["name:other payee"] = Rule(key: "name:other payee", category: "food", label: "Other")
        l.state.budgets["custom.pets"] = 3000
        l.state.mandates = [MandateHint(amount: 500, due: day, purpose: "Pet insurance", category: "custom.pets")]
        check(l.paymentCount(in: "custom.pets") == 2, "the count leaves out hidden repeats")
        check(!l.removeCategory(id: "food", moveTo: Category.uncategorized), "a built-in category cannot be deleted")
        check(!l.removeCategory(id: "custom.pets", moveTo: "custom.pets") && !l.removeCategory(id: "custom.pets", moveTo: "nope"), "it must move to another real category")
        check(l.removeCategory(id: "custom.pets", moveTo: "shopping"), "deleted, moving to Shopping")
        let byID = Dictionary(uniqueKeysWithValues: l.state.txns.map { ($0.id, $0) })
        check(!l.categories.contains { $0.id == "custom.pets" } && byID["t1"]?.category == "shopping" && byID["t2"]?.category == "shopping"
              && byID["t3"]?.category == "shopping" && byID["t4"]?.category == "food", "its payments (hidden repeats too) move; others stay")
        check(byID["t1"]?.categorySource == .user && byID["t5"]?.suggestion == nil, "your own choice stays yours; a suggestion of it goes")
        check(l.state.rules["name:xyzzy zeta"]?.category == "shopping" && l.state.rules["name:other payee"]?.category == "food", "its rules move")
        check(l.state.budgets["custom.pets"] == nil && l.state.mandates.first?.category == "shopping", "its budget goes; bill notices move")

        // Deleting into Uncategorised: back to be sorted, and its rules go.
        l.state.txns = [txn("u1", "custom.kids-school", name: "PLUGH QUUX"), txn("u2", "food")]
        l.state.rules["name:plugh quux"] = Rule(key: "name:plugh quux", category: "custom.kids-school", label: "Plugh")
        check(l.removeCategory(id: "custom.kids-school", moveTo: Category.uncategorized), "deleted, back to Uncategorised")
        let u1 = l.state.txns.first { $0.id == "u1" }
        check(u1?.category == Category.uncategorized && u1?.categorySource == CategorySource.none && l.uncategorized.contains { $0.id == "u1" },
              "its payments are unsorted again and show in the check-in")
        check(l.state.rules["name:plugh quux"] == nil && l.state.txns.first { $0.id == "u2" }?.category == "food", "its rules go; other payments stay")

        // Saved and read back; a name saved twice by an older version is listed once.
        let again = try? JSONDecoder().decode(LedgerState.self, from: (try? JSONEncoder().encode(l.state)) ?? Data())
        check(again?.customCategories.map { $0.id } == l.state.customCategories.map { $0.id } && again?.customCategories.first?.builtIn == false,
              "your categories are saved")
        var twice = Ledger(state: LedgerState(), db: MerchantDB(entries: []))
        let dup = Category(id: "custom.gym", name: "Gym", symbol: "dumbbell.fill", colorHex: "#66BB6A", kind: .expense, builtIn: false)
        twice.state.customCategories = [dup, dup]
        check(twice.categories.filter { $0.id == "custom.gym" }.count == 1, "a category saved twice is listed once")
    }
}
