import Foundation

/// Picks an icon and a colour for a category of yours from its name and what it is for: the words first, then (for
/// words it does not know, such as a brand) what Wikipedia and DuckDuckGo say about them.
enum CategoryMatch {
    /// Icons the picker offers (the app leaves out any the phone's iOS lacks).
    static let symbols = [
        "tag.fill", "star.fill", "heart.fill", "pawprint.fill", "leaf.fill", "gift.fill",
        "cart.fill", "bag.fill", "basket.fill", "tshirt.fill", "eyeglasses", "scissors",
        "fork.knife", "cup.and.saucer.fill", "wineglass.fill", "birthday.cake.fill", "takeoutbag.and.cup.and.straw.fill", "carrot.fill",
        "house.fill", "bed.double.fill", "sofa.fill", "lightbulb.fill", "drop.fill", "flame.fill",
        "car.fill", "car.2.fill", "bus.fill", "tram.fill", "bicycle", "scooter",
        "fuelpump.fill", "bolt.car.fill", "airplane", "ferry.fill", "suitcase.fill", "map.fill",
        "cross.case.fill", "pills.fill", "stethoscope", "dumbbell.fill", "figure.walk", "figure.and.child.holdinghands",
        "graduationcap.fill", "book.fill", "pencil", "paintbrush.fill", "music.note", "guitars.fill",
        "gamecontroller.fill", "film.fill", "tv.fill", "theatermasks.fill", "ticket.fill", "trophy.fill",
        "laptopcomputer", "iphone", "headphones", "camera.fill", "wifi", "phone.fill",
        "wrench.and.screwdriver.fill", "hammer.fill", "building.2.fill", "building.columns.fill", "briefcase.fill", "person.2.fill",
        "person.crop.circle.fill", "creditcard.fill", "banknote.fill", "indianrupeesign.circle.fill", "chart.line.uptrend.xyaxis", "sparkles",
        "diamond.fill", "shield.fill",
    ]

    static let orange = "#FF8A3D", red = "#EF5350", pink = "#E91E63", purple = "#AB47BC", violet = "#7E57C2", indigo = "#5C6BC0",
                sky = "#29B6F6", cyan = "#26C6DA", teal = "#26A69A", green = "#66BB6A", lime = "#9CCC65", yellow = "#FFCA28",
                gold = "#D4AF37", brown = "#A1887F", slate = "#90A4AE", grey = "#BDBDBD"

    /// Colours the picker offers.
    static let palette = [orange, red, pink, purple, violet, indigo, sky, cyan, teal, green, lime, yellow, gold, brown, slate, grey]

    struct Entry {
        let symbol: String
        let color: String
        let words: [String]
    }

    /// Words that point to each icon, and a colour that suits it. Earlier entries win a tie.
    static let table: [Entry] = [
        Entry(symbol: "pawprint.fill", color: teal, words: ["pet", "pets", "dog", "dogs", "puppy", "cat", "cats", "kitten", "vet", "veterinary",
            "kennel", "pedigree", "whiskas", "drools", "aquarium", "fish", "bird", "parrot", "grooming", "pet food", "dog food", "cat food", "pet care"]),
        Entry(symbol: "figure.and.child.holdinghands", color: teal, words: ["kid", "kids", "child", "children", "son", "daughter", "baby",
            "babies", "toddler", "infant", "daycare", "creche", "nanny", "diaper", "diapers", "parenting"]),
        Entry(symbol: "person.2.fill", color: teal, words: ["family", "friend", "friends", "parent", "parents", "mother", "mom", "mum", "amma",
            "father", "dad", "appa", "brother", "sister", "relative", "relatives", "people", "maid", "cook", "driver", "staff",
            "house help", "domestic help"]),
        Entry(symbol: "heart.fill", color: pink, words: ["love", "partner", "girlfriend", "boyfriend", "wife", "husband", "spouse", "date",
            "dating", "romance", "charity", "donation", "donations", "donate", "ngo", "wedding", "weddings", "marriage", "engagement"]),
        Entry(symbol: "diamond.fill", color: gold, words: ["jewellery", "jewelry", "jeweller", "jeweler", "jewel", "jewels", "diamond", "diamonds",
            "gold", "silver", "ring", "rings", "necklace", "earrings", "bangles", "ornament", "ornaments", "tanishq", "caratlane"]),
        Entry(symbol: "sparkles", color: gold, words: ["temple", "puja", "pooja", "prayer", "prayers", "mandir", "church", "mosque", "gurudwara",
            "religious", "spiritual", "festival", "festivals", "diwali", "holi", "eid", "navratri", "ganesh", "ritual", "rituals",
            "cleaning", "housekeeping"]),
        Entry(symbol: "gift.fill", color: pink, words: ["gift", "gifts", "present", "presents", "shagun", "rakhi", "hamper", "hampers", "return gift"]),
        Entry(symbol: "birthday.cake.fill", color: pink, words: ["birthday", "birthdays", "cake", "cakes", "bakery", "celebration",
            "celebrations", "party", "parties", "anniversary"]),
        Entry(symbol: "fork.knife", color: orange, words: ["food", "restaurant", "restaurants", "dining", "dine", "dinner", "lunch", "breakfast",
            "meal", "meals", "dhaba", "biryani", "pizza", "burger", "tiffin", "mess", "canteen", "eating out", "eat out"]),
        Entry(symbol: "takeoutbag.and.cup.and.straw.fill", color: orange, words: ["takeaway", "takeout", "delivery", "swiggy", "zomato", "snack",
            "snacks", "junk food", "fast food", "food delivery", "order in"]),
        Entry(symbol: "cup.and.saucer.fill", color: brown, words: ["coffee", "tea", "chai", "cafe", "starbucks", "ccd"]),
        Entry(symbol: "wineglass.fill", color: purple, words: ["alcohol", "drink", "drinks", "wine", "beer", "bar", "pub", "liquor", "whisky",
            "whiskey", "booze", "cocktail", "cocktails", "vodka", "rum"]),
        Entry(symbol: "carrot.fill", color: lime, words: ["diet", "nutrition", "salad", "vegan", "healthy", "protein", "keto"]),
        Entry(symbol: "basket.fill", color: lime, words: ["vegetable", "vegetables", "veggies", "fruit", "fruits", "sabzi", "bazaar", "mandi",
            "dairy", "milk", "eggs", "farmers market"]),
        Entry(symbol: "cart.fill", color: lime, words: ["grocery", "groceries", "supermarket", "kirana", "provision", "provisions", "bigbasket",
            "blinkit", "zepto", "dmart", "instamart", "ration"]),
        Entry(symbol: "bag.fill", color: pink, words: ["shopping", "shop", "mall", "amazon", "flipkart", "myntra", "ajio", "purchase", "purchases",
            "online shopping"]),
        Entry(symbol: "tshirt.fill", color: pink, words: ["clothes", "clothing", "apparel", "dress", "dresses", "shirt", "shirts", "saree",
            "sarees", "kurta", "fashion", "garment", "garments", "laundry", "ironing", "tailor", "shoes", "footwear", "dry cleaning"]),
        Entry(symbol: "eyeglasses", color: indigo, words: ["glasses", "spectacles", "eyewear", "lens", "lenses", "optician", "optical", "eye", "eyes"]),
        Entry(symbol: "scissors", color: pink, words: ["salon", "haircut", "hair", "barber", "parlour", "parlor", "beauty", "spa", "manicure",
            "pedicure", "waxing", "threading", "facial", "grooming", "makeup", "cosmetics", "skincare"]),
        Entry(symbol: "house.fill", color: brown, words: ["home", "house", "rent", "flat", "apartment", "society", "maintenance", "housing",
            "landlord", "home loan"]),
        Entry(symbol: "bed.double.fill", color: brown, words: ["hostel", "pg", "mattress", "bedding", "airbnb", "accommodation", "lodge", "oyo",
            "paying guest"]),
        Entry(symbol: "sofa.fill", color: brown, words: ["furniture", "sofa", "decor", "decoration", "interior", "interiors", "ikea", "pepperfry",
            "curtain", "curtains", "carpet", "appliance", "appliances"]),
        Entry(symbol: "lightbulb.fill", color: yellow, words: ["electricity", "electric", "power", "bescom", "light", "lights", "bulb",
            "power bill", "electricity bill"]),
        Entry(symbol: "drop.fill", color: cyan, words: ["water", "bisleri", "plumbing", "plumber", "water bill", "water can"]),
        Entry(symbol: "flame.fill", color: orange, words: ["gas", "lpg", "cylinder", "indane", "cooking gas", "piped gas", "hp gas", "bharat gas"]),
        Entry(symbol: "fuelpump.fill", color: yellow, words: ["fuel", "petrol", "diesel", "cng", "petrol pump", "gas station"]),
        Entry(symbol: "bolt.car.fill", color: green, words: ["ev", "charging", "charger", "tesla", "ev charging", "electric car"]),
        Entry(symbol: "car.fill", color: sky, words: ["car", "cars", "vehicle", "parking", "toll", "fastag", "car wash", "car service"]),
        Entry(symbol: "car.2.fill", color: sky, words: ["cab", "cabs", "taxi", "uber", "ola", "ride", "rides", "carpool"]),
        Entry(symbol: "scooter", color: sky, words: ["scooter", "bike", "bikes", "motorbike", "motorcycle", "activa", "rapido", "ather", "two wheeler"]),
        Entry(symbol: "bicycle", color: green, words: ["cycle", "cycling", "bicycle"]),
        Entry(symbol: "bus.fill", color: sky, words: ["bus", "buses", "ksrtc", "bmtc", "commute", "commuting", "shuttle"]),
        Entry(symbol: "tram.fill", color: sky, words: ["metro", "train", "trains", "railway", "railways", "irctc", "local train"]),
        Entry(symbol: "airplane", color: cyan, words: ["travel", "flight", "flights", "airline", "airlines", "airport", "vacation", "holiday",
            "holidays", "makemytrip", "goibibo", "cleartrip"]),
        Entry(symbol: "suitcase.fill", color: cyan, words: ["trip", "trips", "luggage", "hotel", "hotels", "resort", "resorts", "tour", "tours",
            "tourism", "packing", "visa", "passport"]),
        Entry(symbol: "ferry.fill", color: cyan, words: ["ferry", "cruise", "boat", "boating", "ship"]),
        Entry(symbol: "map.fill", color: green, words: ["sightseeing", "outing", "outings", "trek", "trekking", "hiking", "adventure", "explore",
            "picnic", "camping"]),
        Entry(symbol: "cross.case.fill", color: red, words: ["health", "medical", "hospital", "hospitals", "clinic", "checkup", "treatment",
            "surgery", "dental", "dentist", "lab", "diagnostics", "first aid"]),
        Entry(symbol: "pills.fill", color: red, words: ["medicine", "medicines", "pharmacy", "chemist", "pills", "supplement", "supplements",
            "vitamins", "medplus", "pharmeasy"]),
        Entry(symbol: "stethoscope", color: red, words: ["doctor", "doctors", "consultation", "physician", "specialist", "therapy", "therapist",
            "physio", "physiotherapy", "counselling", "counseling", "psychiatrist"]),
        Entry(symbol: "dumbbell.fill", color: green, words: ["gym", "fitness", "workout", "workouts", "exercise", "cult", "cultfit", "trainer",
            "crossfit", "weights", "personal trainer"]),
        Entry(symbol: "figure.walk", color: green, words: ["walk", "walking", "running", "run", "marathon", "yoga", "steps", "pilates", "zumba", "dance"]),
        Entry(symbol: "trophy.fill", color: gold, words: ["sport", "sports", "cricket", "football", "tournament", "badminton", "tennis", "match",
            "matches", "league", "competition", "swimming", "chess"]),
        Entry(symbol: "graduationcap.fill", color: indigo, words: ["school", "college", "university", "education", "tuition", "tuitions", "coaching",
            "course", "courses", "exam", "exams", "degree", "kumon", "byjus", "class", "classes", "tutor", "tutoring", "learning",
            "school fees", "college fees", "tuition fees", "exam fees"]),
        Entry(symbol: "book.fill", color: indigo, words: ["book", "books", "reading", "kindle", "library", "magazine", "magazines", "newspaper",
            "novel", "novels", "comics"]),
        Entry(symbol: "pencil", color: indigo, words: ["stationery", "notebook", "notebooks", "pen", "pens", "writing", "homework", "office supplies"]),
        Entry(symbol: "paintbrush.fill", color: purple, words: ["art", "arts", "painting", "paint", "craft", "crafts", "hobby", "hobbies",
            "drawing", "design", "painter"]),
        Entry(symbol: "music.note", color: purple, words: ["music", "spotify", "song", "songs", "concert", "concerts", "gaana", "wynk", "singing",
            "music lessons"]),
        Entry(symbol: "guitars.fill", color: purple, words: ["guitar", "instrument", "instruments", "piano", "violin", "drums", "band", "music class"]),
        Entry(symbol: "gamecontroller.fill", color: purple, words: ["game", "games", "gaming", "playstation", "xbox", "steam", "toy", "toys",
            "console", "video games"]),
        Entry(symbol: "film.fill", color: purple, words: ["movie", "movies", "cinema", "film", "films", "pvr", "inox", "bookmyshow"]),
        Entry(symbol: "tv.fill", color: purple, words: ["tv", "television", "ott", "netflix", "hotstar", "disney", "cable", "dth", "streaming",
            "youtube", "prime video", "tata play"]),
        Entry(symbol: "theatermasks.fill", color: purple, words: ["theatre", "theater", "drama", "play", "plays", "show", "shows", "comedy",
            "standup", "stand up"]),
        Entry(symbol: "ticket.fill", color: purple, words: ["ticket", "tickets", "event", "events", "entry", "pass", "passes", "fest"]),
        Entry(symbol: "headphones", color: purple, words: ["headphones", "earphones", "audio", "podcast", "podcasts", "audible", "audiobook",
            "audiobooks"]),
        Entry(symbol: "camera.fill", color: slate, words: ["camera", "photography", "photo", "photos", "prints", "photoshoot"]),
        Entry(symbol: "laptopcomputer", color: slate, words: ["laptop", "computer", "pc", "software", "apps", "app", "cloud", "hosting", "domain",
            "tech", "saas", "work from home"]),
        Entry(symbol: "iphone", color: slate, words: ["phone", "mobile", "recharge", "prepaid", "postpaid", "jio", "airtel", "smartphone",
            "gadget", "gadgets", "accessories"]),
        Entry(symbol: "wifi", color: sky, words: ["internet", "wifi", "broadband", "fibre", "fiber", "data", "jiofiber"]),
        Entry(symbol: "phone.fill", color: sky, words: ["landline", "calls", "telephone", "phone bill"]),
        Entry(symbol: "wrench.and.screwdriver.fill", color: slate, words: ["repair", "repairs", "service", "servicing", "mechanic", "electrician",
            "carpenter", "fixing", "fix", "tools"]),
        Entry(symbol: "hammer.fill", color: brown, words: ["construction", "renovation", "hardware", "diy", "carpentry", "cement", "home improvement"]),
        Entry(symbol: "building.2.fill", color: slate, words: ["office", "coworking", "workplace", "office rent"]),
        Entry(symbol: "briefcase.fill", color: slate, words: ["work", "job", "business", "freelance", "freelancing", "consulting", "client",
            "clients", "professional", "career", "side business", "side hustle"]),
        Entry(symbol: "building.columns.fill", color: gold, words: ["bank", "banking", "tax", "taxes", "gst", "government", "govt", "fine", "fines",
            "challan", "legal", "court", "lawyer", "rto", "income tax"]),
        Entry(symbol: "shield.fill", color: green, words: ["insurance", "policy", "policies", "premium", "lic", "cover", "protection",
            "term plan", "health insurance", "car insurance", "life insurance"]),
        Entry(symbol: "creditcard.fill", color: gold, words: ["card", "cards", "emi", "emis", "credit card", "card bill", "card payment"]),
        Entry(symbol: "banknote.fill", color: gold, words: ["cash", "loan", "loans", "lend", "lending", "lent", "borrow", "borrowed", "udhar",
            "salary", "income", "allowance", "wage", "wages", "saving", "savings", "pocket money"]),
        Entry(symbol: "indianrupeesign.circle.fill", color: gold, words: ["rupee", "rupees", "budget", "kharcha", "household expenses"]),
        Entry(symbol: "chart.line.uptrend.xyaxis", color: gold, words: ["investment", "investments", "invest", "investing", "stock", "stocks",
            "share", "shares", "trading", "sip", "crypto", "bitcoin", "zerodha", "groww", "dhan", "portfolio", "nifty", "sensex", "options",
            "futures", "mutual fund", "mutual funds"]),
        Entry(symbol: "person.crop.circle.fill", color: teal, words: ["personal", "self", "myself", "me time"]),
        Entry(symbol: "star.fill", color: gold, words: ["special", "favourite", "favorite", "luxury", "treat", "treats", "reward",
            "rewards", "bonus", "wishlist"]),
        Entry(symbol: "leaf.fill", color: green, words: ["plant", "plants", "garden", "gardening", "nursery", "seeds", "fertiliser", "fertilizer",
            "organic", "nature", "eco", "compost", "solar"]),
        Entry(symbol: "tag.fill", color: grey, words: ["misc", "miscellaneous", "sundry", "various", "general", "random"]),
    ]

    /// Colours named in the text win over the icon's own.
    static let colorWords: [String: String] = [
        "red": red, "orange": orange, "yellow": yellow, "green": green, "teal": teal, "blue": sky, "cyan": cyan, "purple": purple,
        "violet": violet, "pink": pink, "brown": brown, "grey": grey, "gray": grey, "silver": grey, "gold": gold, "golden": gold,
    ]

    /// Words that say nothing about what a category is: never looked up.
    static let common: Set<String> = [
        "the", "and", "for", "with", "from", "our", "his", "her", "hers", "their", "this", "that", "these", "those", "all", "any", "some",
        "money", "spend", "spent", "spending", "pay", "paid", "paying", "payment", "payments", "thing", "things", "stuff", "expense",
        "expenses", "monthly", "month", "months", "weekly", "week", "daily", "day", "yearly", "year", "every", "each", "also", "just",
        "only", "other", "others", "new", "old", "small", "big", "extra", "more", "less", "like", "etc", "are", "was", "were", "been",
        "its", "you", "your", "yours", "about", "what", "which", "who", "when", "where", "how", "why", "into", "onto", "over", "under",
        "per", "via", "get", "got", "buy", "buying", "bought", "costs", "cost", "bill", "bills", "fee", "fees", "charges", "charge",
        "visit", "visits", "time", "times", "use", "used", "using", "out", "off", "not", "can", "will", "would", "should", "could",
        "may", "might", "must", "has", "have", "had", "does", "did", "done", "make", "made", "category", "categories", "account", "own",
        "mine", "him", "she", "they", "them", "there", "here", "then", "than", "too", "very", "much", "many", "lot", "lots",
    ]

    struct Choice: Equatable {
        var symbol: String
        var color: String
        /// The word that decided it.
        var word: String
        var score: Int
    }

    /// Lower-case words, punctuation gone ("Kid's school-fees" -> kid, s, school, fees).
    static func words(_ text: String) -> [String] {
        MerchantDB.normalize(text).split(separator: " ").map(String.init)
    }

    /// A plural's singular, so "groceries" finds "grocery" and "classes" finds "class".
    static func stem(_ w: String) -> String {
        if w.count > 4, w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.count > 4, w.hasSuffix("ses") || w.hasSuffix("xes") || w.hasSuffix("ches") || w.hasSuffix("shes") { return String(w.dropLast(2)) }
        if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss"), !w.hasSuffix("us") { return String(w.dropLast()) }
        return w
    }

    /// Each entry's words, stemmed, each form once ("pet" and "pets" count as one word).
    private static let prepared: [(single: Set<String>, all: [(stem: String, word: String)])] = table.map { e in
        var single = Set<String>()
        var all: [(stem: String, word: String)] = []
        var seen = Set<String>()
        for w in e.words {
            let s = words(w).map(stem).joined(separator: " ")
            guard seen.insert(s).inserted else { continue }
            if !s.contains(" ") { single.insert(s) }
            all.append((s, w))
        }
        return (single, all)
    }

    /// Every one-word stem the table knows.
    static let known: Set<String> = prepared.reduce(into: Set<String>()) { $0.formUnion($1.single) }

    /// The best icon and colour for the words, or nil when none of them says anything. The name counts most, then
    /// what it is for, then `extra` (text found on the web about a word).
    static func choose(name: String, about: String, extra: [String] = []) -> Choice? {
        var scores = [Int](repeating: 0, count: table.count)
        var decided = [String?](repeating: nil, count: table.count)
        func add(_ text: String, word: Int, phrase: Int) {
            let stems = words(text).map(stem)
            guard !stems.isEmpty else { return }
            let have = Set(stems)
            let joined = " " + stems.joined(separator: " ") + " "
            for (i, p) in prepared.enumerated() {
                for (s, w) in p.all {
                    let isPhrase = s.contains(" ")
                    guard isPhrase ? joined.contains(" " + s + " ") : have.contains(s) else { continue }
                    scores[i] += isPhrase ? phrase : word
                    if decided[i] == nil { decided[i] = w }
                }
            }
        }
        add(name, word: 3, phrase: 4)
        add(about, word: 2, phrase: 3)
        for t in extra { add(t, word: 1, phrase: 2) }
        var best = -1
        for i in table.indices where scores[i] > 0 && (best < 0 || scores[i] > scores[best]) { best = i }
        guard best >= 0 else { return nil }
        return Choice(symbol: table[best].symbol, color: colorNamed(in: name + " " + about) ?? table[best].color,
                      word: decided[best] ?? "", score: scores[best])
    }

    /// A colour the person named ("green", "gold").
    static func colorNamed(in text: String) -> String? {
        for w in words(text) { if let c = colorWords[w] { return c } }
        return nil
    }

    /// Words worth a look on the web: not ones the table knows or that say nothing, no digits, the name's first.
    static func unknownWords(name: String, about: String) -> [String] {
        var out: [String] = []
        for w in words(name) + words(about) where w.count >= 3 && !w.contains(where: { $0.isNumber }) && !common.contains(w)
            && !known.contains(stem(w)) && colorWords[w] == nil && !out.contains(w) {
            out.append(w)
        }
        return Array(out.prefix(3))
    }

    /// A word of theirs the table knows, to look an unknown word up with ("pedigree" with "food").
    static func contextWord(name: String, about: String) -> String? {
        (words(name) + words(about)).first { $0.count >= 3 && !common.contains($0) && known.contains(stem($0)) }
    }
}

/// Looks up the words of a category's name and description that `CategoryMatch` does not know. Sends single words
/// (with one word of theirs the table knows, for context), never the whole description.
struct CategoryWebLookup {
    var session: URLSession = .shared

    struct Suggestion {
        var choice: CategoryMatch.Choice
        /// What decided it, to show under the field.
        var because: String
    }

    func suggest(name: String, about: String) async -> Suggestion? {
        let local = CategoryMatch.choose(name: name, about: about)
        // Their own words settle it: a word of the name, or two of the description.
        if let l = local, l.score >= 3 { return Suggestion(choice: l, because: "From \u{201C}\(l.word)\u{201D} in what you wrote.") }
        var found: [String] = []
        var looked: [String] = []
        let context = CategoryMatch.contextWord(name: name, about: about)
        for w in CategoryMatch.unknownWords(name: name, about: about).prefix(2) {
            if Task.isCancelled { return nil }
            var text = await wikipedia(w, context: context)
            if text == nil { text = await duckduckgo(w) }
            if let t = text {
                found.append(t)
                looked.append(w)
            }
        }
        if Task.isCancelled { return nil }
        if !found.isEmpty, let c = CategoryMatch.choose(name: name, about: about, extra: found), c != local {
            let what = looked.map { "\u{201C}\($0.capitalized)\u{201D}" }.joined(separator: " and ")
            return Suggestion(choice: c, because: "Looked up \(what) on the web: it points to \u{201C}\(c.word)\u{201D}.")
        }
        if let l = local { return Suggestion(choice: l, because: "From \u{201C}\(l.word)\u{201D} in what you wrote.") }
        return nil
    }

    private func getJSON(_ url: URL) async -> Any? {
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue(FreeLookup.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await session.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    /// Wikipedia's search: the title and snippet of the first page whose title has the word.
    private func wikipedia(_ word: String, context: String?) async -> String? {
        var c = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        c.queryItems = [
            .init(name: "action", value: "query"), .init(name: "list", value: "search"),
            .init(name: "srsearch", value: context.map { "\(word) \($0)" } ?? word),
            .init(name: "srlimit", value: "3"), .init(name: "format", value: "json"), .init(name: "srprop", value: "snippet"),
        ]
        guard let url = c.url, let j = await getJSON(url) as? [String: Any],
              let query = j["query"] as? [String: Any], let hits = query["search"] as? [[String: Any]] else { return nil }
        for h in hits {
            let title = h["title"] as? String ?? ""
            guard CategoryMatch.words(title).contains(where: { CategoryMatch.stem($0) == CategoryMatch.stem(word) }) else { continue }
            let snippet = (h["snippet"] as? String ?? "").replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            return title + ": " + snippet
        }
        return nil
    }

    /// DuckDuckGo's instant answer for the word.
    private func duckduckgo(_ word: String) async -> String? {
        var c = URLComponents(string: "https://api.duckduckgo.com/")!
        c.queryItems = [.init(name: "q", value: word), .init(name: "format", value: "json"), .init(name: "no_html", value: "1"),
                        .init(name: "skip_disambig", value: "1")]
        guard let url = c.url, let j = await getJSON(url) as? [String: Any] else { return nil }
        var text = j["AbstractText"] as? String ?? ""
        if text.isEmpty, let topics = j["RelatedTopics"] as? [[String: Any]], let first = topics.first?["Text"] as? String { text = first }
        return text.isEmpty ? nil : String(text.prefix(400))
    }
}
