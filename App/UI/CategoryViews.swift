import SwiftUI
import UIKit

/// Icons and colours offered for your own categories (the lists live in `CategoryMatch`).
enum CategoryStyle {
    static var symbols: [String] { CategoryMatch.symbols }
    /// The icons this iPhone's iOS has (any other is left out of the picker).
    static let available: [String] = CategoryMatch.symbols.filter { UIImage(systemName: $0) != nil }
    static var colors: [String] { CategoryMatch.palette }
}

/// Makes or changes one of your categories. It asks what the category is for, and picks an icon and a colour from
/// those words (looking up on the web the ones it does not know); anything picked by hand stays. `onSaved` gets the
/// saved category (a grid uses it to sort the payment it was opened from into the new category).
struct CategoryEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    /// nil: a new category.
    let original: Category?
    var onSaved: (Category) -> Void
    @State private var name: String
    @State private var about: String
    @State private var symbol: String
    @State private var colorHex: String
    @State private var otherColor: Color
    @State private var kind: CategoryKind
    @State private var moveTo = Category.uncategorized
    @State private var confirmDelete = false
    /// Picked by hand: suggestions leave it alone.
    @State private var iconByHand: Bool
    @State private var colorByHand: Bool
    @State private var looking = false
    @State private var because: String?
    @State private var pending: Task<Void, Never>?
    /// The colour picker is being moved to a suggested colour (not a choice by hand).
    @State private var syncingPicker = false

    init(category: Category? = nil, onSaved: @escaping (Category) -> Void = { _ in }) {
        original = category
        self.onSaved = onSaved
        let hex = category?.colorHex ?? "#D4AF37"
        _name = State(initialValue: category?.name ?? "")
        _about = State(initialValue: category?.about ?? "")
        _symbol = State(initialValue: category?.symbol ?? "tag.fill")
        _colorHex = State(initialValue: hex)
        _otherColor = State(initialValue: Color(hex: hex))
        _kind = State(initialValue: category?.kind ?? .expense)
        // A category that exists keeps its look unless you ask for a suggestion.
        _iconByHand = State(initialValue: category != nil)
        _colorByHand = State(initialValue: category != nil)
    }

    /// Another category with that name.
    private var clash: Category? {
        name.trimmed.isEmpty ? nil : store.ledger.category(named: name, except: original?.id)
    }

    private var preview: Category {
        Category(id: original?.id ?? "preview", name: name.trimmed, symbol: symbol, colorHex: colorHex, kind: kind, builtIn: false)
    }

    private var kindHelp: String {
        switch kind {
        case .expense: return "Counted as spending: in the month's total, the charts and budgets."
        case .income: return "Money coming in. Not counted as spending."
        case .transfer: return "Money moving between your own accounts. Not counted anywhere."
        case .investment: return "Money put into investments. Not counted as spending."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        CategoryIcon(category: preview, size: 44)
                        TextField("Name, for example Pets", text: $name)
                            .font(.title3.weight(.semibold))
                            .textInputAutocapitalization(.words)
                    }
                    if let c = clash {
                        Text("There is already a category called \(c.name).").font(.footnote).foregroundColor(.orange)
                    }
                    Picker("Counts as", selection: $kind) {
                        ForEach(CategoryKind.allCases, id: \.self) { k in Text(k.label).tag(k) }
                    }
                    .pickerStyle(.menu)
                } footer: {
                    Text(kindHelp)
                }
                Section {
                    TextField("One line, for example: food, vet and grooming for our dog", text: $about)
                        .submitLabel(.done)
                        .onSubmit { suggest(after: 0) }
                    if looking {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Finding an icon and colour…").font(.footnote).foregroundColor(Theme.dim)
                        }
                    } else if let b = because {
                        Text(b).font(.footnote).foregroundColor(Theme.dim)
                    }
                    if original != nil || iconByHand || colorByHand {
                        Button("Suggest an icon and colour") {
                            iconByHand = false
                            colorByHand = false
                            suggest(after: 0)
                        }
                        .disabled(name.trimmed.isEmpty && about.trimmed.isEmpty)
                    }
                } header: {
                    Text("What's it for?")
                } footer: {
                    Text("The icon and colour are picked from these words. Words Kubera doesn't know, such as a shop's or brand's name, are looked up on Wikipedia and DuckDuckGo, one word at a time.")
                }
                Section("Colour") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                        ForEach(CategoryStyle.colors, id: \.self) { h in
                            Circle().fill(Color(hex: h))
                                .frame(width: 28, height: 28)
                                .overlay(Circle().stroke(Color.white, lineWidth: colorHex == h ? 2.5 : 0))
                                .contentShape(Circle())
                                .onTapGesture {
                                    colorHex = h
                                    colorByHand = true
                                    syncingPicker = true
                                    otherColor = Color(hex: h)
                                }
                        }
                    }
                    .padding(.vertical, 4)
                    ColorPicker("Another colour", selection: $otherColor, supportsOpacity: false)
                        .onChange(of: otherColor) { c in
                            if syncingPicker { syncingPicker = false; return }
                            colorHex = c.hexString
                            colorByHand = true
                        }
                }
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(CategoryStyle.available, id: \.self) { s in
                            Image(systemName: s)
                                .font(.title3)
                                .frame(width: 40, height: 40)
                                .foregroundColor(symbol == s ? .black : Color(hex: colorHex))
                                .background(Circle().fill(symbol == s ? Color(hex: colorHex) : Color.clear))
                                .contentShape(Circle())
                                .onTapGesture {
                                    symbol = s
                                    iconByHand = true
                                }
                        }
                    }
                    .padding(.vertical, 4)
                }
                if let o = original {
                    let n = store.ledger.paymentCount(in: o.id)
                    Section {
                        Picker(n == 1 ? "Move its payment to" : "Move its \(n) payments to", selection: $moveTo) {
                            ForEach(store.categories.filter { $0.id != o.id }) { c in Text(c.name).tag(c.id) }
                        }
                        .pickerStyle(.menu)
                        Button("Delete \(o.name)", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text(moveTo == Category.uncategorized
                             ? "Its payments go back to the check-in to be sorted again, and rules for it go."
                             : "Its payments and rules move there. A budget for it goes.")
                    }
                }
            }
            .kuberaScreen()
            .navigationTitle(original == nil ? "New category" : "Edit category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(original == nil ? "Add" : "Save") { save() }.disabled(name.trimmed.isEmpty || clash != nil)
                }
            }
            .confirmationDialog("Delete \(original?.name ?? "")?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let o = original { store.removeCategory(o.id, moveTo: moveTo) }
                    Haptic.success()
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its payments move to \(store.category(moveTo).name).")
            }
            // A new category: suggest as you type (a moment after you stop).
            .onChange(of: name) { _ in if original == nil { suggest(after: 1.0) } }
            .onChange(of: about) { _ in if original == nil { suggest(after: 1.0) } }
            .onDisappear { pending?.cancel() }
        }
    }

    /// Picks an icon and colour from the name and what it is for, `after` seconds from now (typing again starts over).
    private func suggest(after delay: Double) {
        pending?.cancel()
        let n = name, a = about
        guard !(n.trimmed.isEmpty && a.trimmed.isEmpty), !(iconByHand && colorByHand) else {
            looking = false
            return
        }
        pending = Task { @MainActor in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            if Task.isCancelled { return }
            looking = true
            let s = await CategoryWebLookup().suggest(name: n, about: a)
            if Task.isCancelled { return }
            looking = false
            guard let s = s else {
                because = "Nothing matched yet. Add a word or two, or pick an icon and colour below."
                return
            }
            if !iconByHand && CategoryStyle.available.contains(s.choice.symbol) { symbol = s.choice.symbol }
            if !colorByHand && s.choice.color != colorHex {
                colorHex = s.choice.color
                syncingPicker = true
                otherColor = Color(hex: s.choice.color)
            }
            because = s.because
            Diag.log("category suggestion name=\(n) about=\(a) -> \(s.choice.symbol) \(s.choice.color) (\(s.because))")
        }
    }

    private func save() {
        pending?.cancel()
        if var c = original {
            c.name = name
            c.about = about
            c.symbol = symbol
            c.colorHex = colorHex
            c.kind = kind
            guard store.updateCategory(c) else { return }
            Haptic.success()
            onSaved(store.category(c.id))
            dismiss()
        } else if let c = store.addCategory(name: name, about: about, symbol: symbol, colorHex: colorHex, kind: kind) {
            Haptic.success()
            onSaved(c)
            dismiss()
        }
    }
}

/// Your categories (to change or delete) and the built-in ones.
struct CategoriesView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    /// Shown as its own sheet (from a link or a test hook) rather than pushed from More.
    var standalone = false
    @State private var sheet: EditSheet?

    enum EditSheet: Identifiable {
        case new
        case edit(Category)
        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let c): return "edit:" + c.id
            }
        }
    }

    var body: some View {
        let yours = store.state.customCategories
        let builtIn = Category.builtIns.filter { $0.id != Category.uncategorized }
        List {
            Section {
                ForEach(yours) { c in
                    Button { sheet = .edit(c) } label: { row(c, editable: true) }.buttonStyle(.plain)
                }
                Button { sheet = .new } label: {
                    Label("New category", systemImage: "plus.circle.fill").foregroundColor(Theme.gold)
                }
            } header: {
                Text("Yours")
            } footer: {
                Text(yours.isEmpty
                     ? "Add your own, for example Pets, Kids or Car. They appear wherever you sort a payment, and in budgets and charts. You can also add one with the New tile while sorting."
                     : "Tap one to change its name, icon or colour, or to delete it.")
            }
            Section {
                ForEach(builtIn) { c in row(c, editable: false) }
            } header: {
                Text("Built in")
            } footer: {
                Text("The number is how many payments are in each category.")
            }
        }
        .kuberaScreen()
        .navigationTitle("Categories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if standalone {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .new: CategoryEditor()
            case .edit(let c): CategoryEditor(category: c)
            }
        }
        .onReceive(router.$diagNewCategory) { on in
            guard on else { return }
            router.diagNewCategory = false
            sheet = .new
        }
    }

    private func row(_ c: Category, editable: Bool) -> some View {
        HStack(spacing: 12) {
            CategoryIcon(category: c, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(c.name).font(.subheadline)
                Text(c.about ?? c.kind.label).font(.caption2).foregroundColor(Theme.faint).lineLimit(1)
            }
            Spacer()
            Text("\(store.ledger.paymentCount(in: c.id))").font(.caption).foregroundColor(Theme.dim).monospacedDigit()
            if editable { Image(systemName: "chevron.right").font(.caption2).foregroundColor(Theme.faint) }
        }
        .contentShape(Rectangle())
    }
}
