import Foundation

// Synthetic data only: never put real messages, names, amounts or accounts here.

extension CoreTests {
    static func categoryMatchTests() {
        print("\n# icon and colour for a new category")
        let symbols = Set(CategoryMatch.symbols)
        check(symbols.count == CategoryMatch.symbols.count && Set(CategoryMatch.palette).count == CategoryMatch.palette.count, "picker icons and colours are listed once each")
        let strays = CategoryMatch.table.filter { !symbols.contains($0.symbol) || !CategoryMatch.palette.contains($0.color) }.map { $0.symbol }
        check(strays.isEmpty, "every matched icon and colour is one the picker offers (\(strays))")

        func pick(_ name: String, _ about: String = "", extra: [String] = []) -> CategoryMatch.Choice? {
            CategoryMatch.choose(name: name, about: about, extra: extra)
        }
        check(pick("Pets")?.symbol == "pawprint.fill" && pick("Pets")?.color == CategoryMatch.teal, "Pets: a paw, in teal")
        check(pick("Bruno", "food and vet visits for our dog")?.symbol == "pawprint.fill", "the description decides when the name says nothing")
        check(pick("Gym")?.symbol == "dumbbell.fill", "Gym: a dumbbell")
        check(pick("Maid", "salary for the house help")?.symbol == "person.2.fill", "household help: people, not the house or the salary")
        check(pick("Weekend drinks")?.symbol == "wineglass.fill", "plural words count (drinks)")
        check(pick("School", "fees and books for the kids")?.symbol == "graduationcap.fill", "the name counts more than the description")
        check(pick("Car", "petrol, service and parking")?.symbol == "car.fill", "several words of the same thing add up")
        check(pick("Monthly groceries")?.symbol == "cart.fill", "groceries finds grocery")
        check(pick("Dog food")?.symbol == "pawprint.fill", "a phrase beats a single word (dog food is not a restaurant)")
        check(pick("Work from home", "laptop and internet")?.symbol == "laptopcomputer", "work from home: a laptop")
        check(pick("Red wine")?.symbol == "wineglass.fill" && pick("Red wine")?.color == CategoryMatch.red, "a colour named in the text is used")
        check(pick("Qwxyz") == nil && pick("") == nil, "no known word: nothing picked")
        check(pick("Gold", "jewellery for the wedding")?.symbol == "diamond.fill" && pick("Gold")?.color == CategoryMatch.gold, "jewellery and gold: a diamond, in gold")
        check(pick("Car insurance")?.symbol == "shield.fill" && pick("Health insurance", "family floater policy")?.symbol == "shield.fill",
              "insurance: a shield, whatever it covers")
        check(pick("Zorblex", extra: ["Zorblex: Zorblex is a chain of fitness clubs and gyms"])?.symbol == "dumbbell.fill",
              "what the web says about an unknown word decides")
        check(pick("Gym", extra: ["Some page about pizza and restaurants"])?.symbol == "dumbbell.fill", "their own words count more than the web's")

        check(CategoryMatch.unknownWords(name: "Zorblex treats", about: "for the dog from Kibblo and 2024 stuff") == ["zorblex", "kibblo"],
              "only unknown words are looked up: no known, filler or number words (\(CategoryMatch.unknownWords(name: "Zorblex treats", about: "for the dog from Kibblo and 2024 stuff")))")
        check(CategoryMatch.contextWord(name: "Zorblex treats", about: "") == "treats", "a word it knows goes with the look-up, for context")
        check(CategoryMatch.stem("groceries") == "grocery" && CategoryMatch.stem("classes") == "class" && CategoryMatch.stem("bus") == "bus"
              && CategoryMatch.stem("glasses") == CategoryMatch.stem("glass"), "plurals")

        // What a category is for is saved with it.
        var l = Ledger(state: LedgerState(), db: MerchantDB(entries: []))
        let c = l.addCategory(name: "Pets", about: "  food,  vet and grooming  ", symbol: "pawprint.fill", colorHex: CategoryMatch.teal, kind: .expense)
        check(c?.about == "food, vet and grooming", "the description is kept, tidied")
        check(l.addCategory(name: "Gym", about: "   ", symbol: "dumbbell.fill", colorHex: CategoryMatch.green, kind: .expense)?.about == nil, "an empty one is not kept")
        if var p = c {
            p.about = "our dog"
            check(l.updateCategory(p) && l.categories.first { $0.id == p.id }?.about == "our dog", "and can be changed")
        }
        let back = try? JSONDecoder().decode(LedgerState.self, from: (try? JSONEncoder().encode(l.state)) ?? Data())
        check(back?.customCategories.first?.about == "our dog", "saved with the data")
        let old = ##"{"customCategories":[{"id":"custom.x","name":"X","symbol":"tag.fill","colorHex":"#BDBDBD","kind":"expense","builtIn":false}]}"##
        check((try? JSONDecoder().decode(LedgerState.self, from: Data(old.utf8)))?.customCategories.first?.about == nil, "an older file's category has none")
    }
}
