import SwiftUI
import UIKit

/// Icons and colours offered for your own categories.
enum CategoryStyle {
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
    ]
    /// The icons this iPhone's iOS has (any other is left out of the picker).
    static let available: [String] = symbols.filter { UIImage(systemName: $0) != nil }

    static let colors = ["#FF8A3D", "#EF5350", "#E91E63", "#AB47BC", "#7E57C2", "#5C6BC0", "#29B6F6", "#26C6DA",
                         "#26A69A", "#66BB6A", "#9CCC65", "#FFCA28", "#D4AF37", "#A1887F", "#90A4AE", "#BDBDBD"]
}

/// Makes or changes one of your categories. `onSaved` gets the saved category (a grid uses it to sort the payment
/// it was opened from into the new category).
struct CategoryEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    /// nil: a new category.
    let original: Category?
    var onSaved: (Category) -> Void
    @State private var name: String
    @State private var symbol: String
    @State private var colorHex: String
    @State private var otherColor: Color
    @State private var kind: CategoryKind
    @State private var moveTo = Category.uncategorized
    @State private var confirmDelete = false

    init(category: Category? = nil, onSaved: @escaping (Category) -> Void = { _ in }) {
        original = category
        self.onSaved = onSaved
        let hex = category?.colorHex ?? "#D4AF37"
        _name = State(initialValue: category?.name ?? "")
        _symbol = State(initialValue: category?.symbol ?? "tag.fill")
        _colorHex = State(initialValue: hex)
        _otherColor = State(initialValue: Color(hex: hex))
        _kind = State(initialValue: category?.kind ?? .expense)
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
                Section("Colour") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 12) {
                        ForEach(CategoryStyle.colors, id: \.self) { h in
                            Circle().fill(Color(hex: h))
                                .frame(width: 28, height: 28)
                                .overlay(Circle().stroke(Color.white, lineWidth: colorHex == h ? 2.5 : 0))
                                .contentShape(Circle())
                                .onTapGesture { colorHex = h; otherColor = Color(hex: h) }
                        }
                    }
                    .padding(.vertical, 4)
                    ColorPicker("Another colour", selection: $otherColor, supportsOpacity: false)
                        .onChange(of: otherColor) { c in
                            let hex = c.hexString
                            if hex != colorHex { colorHex = hex }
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
                                .onTapGesture { symbol = s }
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
        }
    }

    private func save() {
        if var c = original {
            c.name = name
            c.symbol = symbol
            c.colorHex = colorHex
            c.kind = kind
            guard store.updateCategory(c) else { return }
            Haptic.success()
            onSaved(store.category(c.id))
            dismiss()
        } else if let c = store.addCategory(name: name, symbol: symbol, colorHex: colorHex, kind: kind) {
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
                Text(c.kind.label).font(.caption2).foregroundColor(Theme.faint)
            }
            Spacer()
            Text("\(store.ledger.paymentCount(in: c.id))").font(.caption).foregroundColor(Theme.dim).monospacedDigit()
            if editable { Image(systemName: "chevron.right").font(.caption2).foregroundColor(Theme.faint) }
        }
        .contentShape(Rectangle())
    }
}
