import SwiftUI

struct ShoppingListView: View {
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth
    @Environment(\.scenePhase) private var scenePhase
    @State private var showHousehold = false
    @State private var confirmClear = false
    @State private var noteItem: CartItem?
    @State private var noteText = ""

    var body: some View {
        NavigationStack {
            Group {
                if auth.isSignedIn {
                    content
                } else {
                    SignInPromptView(message: "התחבר כדי לנהל רשימת קניות ולשתף אותה עם בני הבית.")
                }
            }
            .navigationTitle("רשימת קניות")
            .toolbar {
                if auth.isSignedIn {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showHousehold = true } label: { Image(systemName: "person.2") }
                            .accessibilityLabel("שיתוף עם בני הבית")
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button(role: .destructive) { confirmClear = true } label: { Image(systemName: "trash") }
                            .disabled(model.cart.isEmpty)
                            .accessibilityLabel("ניקוי הרשימה")
                    }
                }
            }
            .productDestinations()
        }
        .sheet(isPresented: $showHousehold) { HouseholdView().appEnvironment(model) }
        .confirmationDialog("לנקות את כל רשימת הקניות?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("ניקוי הרשימה", role: .destructive) { Task { await model.clearCart() } }
            Button("ביטול", role: .cancel) {}
        } message: {
            Text("הרשימה משותפת, אז היא תתנקה גם אצל בני הבית.")
        }
        .alert("הערה למוצר", isPresented: Binding(get: { noteItem != nil }, set: { if !$0 { noteItem = nil } })) {
            TextField("למשל: הכי טרי שיש", text: $noteText)
            Button("שמירה") {
                if let item = noteItem { Task { await model.setNote(item, note: noteText) } }
                noteItem = nil
            }
            Button("ביטול", role: .cancel) { noteItem = nil }
        }
        .onChange(of: scenePhase) { _, phase in
            // The list is shared, so pick up changes from other household members.
            if phase == .active && auth.isSignedIn { Task { await model.loadCart() } }
        }
    }

    private var toBuy: [CartItem] { model.cart.filter { !$0.checked } }
    private var inBasket: [CartItem] { model.cart.filter(\.checked) }
    private var total: Double { model.cart.reduce(0) { $0 + $1.lineTotal } }

    private struct CartGroup: Identifiable {
        let name: String
        let items: [CartItem]
        var id: String { name }
    }

    /// Unchecked items grouped by category, in the order they were added.
    private var groups: [CartGroup] {
        var order: [String] = []
        var byName: [String: [CartItem]] = [:]
        for item in toBuy {
            let name = (item.category?.isEmpty == false ? item.category : nil) ?? "אחר"
            if byName[name] == nil { order.append(name) }
            byName[name, default: []].append(item)
        }
        return order.map { CartGroup(name: $0, items: byName[$0] ?? []) }
    }

    @ViewBuilder
    private var content: some View {
        if model.cart.isEmpty {
            ContentUnavailableView {
                Label("הרשימה ריקה", systemImage: "cart")
            } description: {
                Text("הוסף מוצרים מהמחירון, מהמבצעים או ממתכון.")
            } actions: {
                if model.isLoadingCart { ProgressView() }
            }
            .refreshable { await model.loadCart() }
            .task { await model.loadCart() }
        } else {
            List {
                Section {
                    HStack {
                        Text("סה״כ משוער").font(.headline)
                        Spacer()
                        Text(total.shekel).font(.title3.bold().monospacedDigit()).foregroundStyle(Color.priceGreen)
                    }
                    Text("\(model.cartCount) פריטים · \(inBasket.count) מתוך \(model.cart.count) בעגלה")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(groups) { group in
                    Section(group.name) {
                        ForEach(group.items) { item in row(item) }
                    }
                }

                if !inBasket.isEmpty {
                    Section("כבר בעגלה") {
                        ForEach(inBasket) { item in row(item) }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await model.loadCart() }
            .task { await model.loadCart() }
        }
    }

    private func row(_ item: CartItem) -> some View {
        CartRow(item: item)
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    Task { await model.remove(item.itemCode) }
                } label: {
                    Label("מחיקה", systemImage: "trash")
                }
                Button {
                    noteText = item.note ?? ""
                    noteItem = item
                } label: {
                    Label("הערה", systemImage: "square.and.pencil")
                }
                .tint(.orange)
            }
    }
}

private struct CartRow: View {
    let item: CartItem
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            Button {
                Task { await model.toggleChecked(item) }
            } label: {
                Image(systemName: item.checked ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.checked ? Color.priceGreen : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.checked ? "סמן כלא נאסף" : "סמן כנאסף")

            NavigationLink(value: ProductRef(code: item.itemCode)) {
                HStack(spacing: 10) {
                    ProductImage(itemCode: item.itemCode, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.itemName)
                            .font(.subheadline.weight(.semibold))
                            .strikethrough(item.checked)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text("\(item.itemPrice.shekel) × \(item.quantity) = \(item.lineTotal.shekel)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if let label = item.promoLabel, !label.isEmpty {
                            Text(label).font(.caption2.bold()).foregroundStyle(Color.brand).lineLimit(2)
                        }
                        if let note = item.note, !note.isEmpty {
                            Label(note, systemImage: "text.bubble").font(.caption2).foregroundStyle(.orange)
                        }
                    }
                }
            }

            CartControl(item: CartCandidate(item))
        }
        .opacity(item.checked ? 0.55 : 1)
    }
}
