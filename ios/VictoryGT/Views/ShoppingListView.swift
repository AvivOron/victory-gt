import SwiftUI

struct ShoppingListView: View {
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth
    @Environment(\.scenePhase) private var scenePhase
    @State private var showHousehold = false
    @State private var confirmClear = false
    @State private var confirmClearChecked = false
    @State private var clearedChecked = 0
    @State private var path = NavigationPath()
    @State private var noteItem: CartItem?
    @State private var noteText = ""

    var body: some View {
        NavigationStack(path: $path) {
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
                        Menu {
                            Button(role: .destructive) { confirmClearChecked = true } label: {
                                Label("ניקוי מה שסומן (\(inBasket.count))", systemImage: "checkmark.circle")
                            }
                            .disabled(inBasket.isEmpty)
                            Button(role: .destructive) { confirmClear = true } label: {
                                Label("ניקוי כל הרשימה", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "trash")
                        }
                        .disabled(model.cart.isEmpty)
                        .accessibilityLabel("ניקוי")
                    }
                }
            }
            .scanButton()
            .productDestinations()
        }
        .scannerHost(path: $path)
        .sensoryFeedback(.success, trigger: clearedChecked)
        .confirmationDialog("להסיר את \(inBasket.count) המוצרים שסומנו?", isPresented: $confirmClearChecked, titleVisibility: .visible) {
            Button("ניקוי מה שסומן", role: .destructive) {
                Task {
                    await model.clearChecked()
                    clearedChecked += 1
                }
            }
            Button("ביטול", role: .cancel) {}
        } message: {
            Text("המוצרים שכבר בעגלה יוסרו מהרשימה, גם אצל בני הבית.")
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
                    CartSummaryCard(total: total, units: model.cartCount, collected: inBasket.count, lines: model.cart.count)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                ForEach(groups) { group in
                    Section {
                        ForEach(group.items) { item in row(item) }
                    } header: {
                        sectionHeader(group.name, count: group.items.count)
                    }
                }

                if !inBasket.isEmpty {
                    Section {
                        ForEach(inBasket) { item in row(item) }
                    } header: {
                        HStack(spacing: 10) {
                            sectionHeader("כבר בעגלה", count: inBasket.count, systemImage: "checkmark.circle.fill")
                            Button(role: .destructive) {
                                confirmClearChecked = true
                            } label: {
                                Label("ניקוי", systemImage: "xmark.circle.fill")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.brand.opacity(0.12), in: Capsule())
                                    .foregroundStyle(Color.brand)
                            }
                            .buttonStyle(.borderless)
                            .textCase(nil)
                            .accessibilityLabel("ניקוי המוצרים שסומנו")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .animation(Theme.springy, value: model.cart)
            .refreshable { await model.loadCart() }
            .task { await model.loadCart() }
        }
    }

    private func sectionHeader(_ title: String, count: Int, systemImage: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage).foregroundStyle(Color.priceGreen)
            }
            Text(title)
            Spacer()
            Text("\(count)")
                .font(.caption.weight(.bold).monospacedDigit())
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.08), in: Capsule())
        }
        .font(.subheadline.weight(.bold))
        .foregroundStyle(.primary)
        .textCase(nil)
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
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .sensoryFeedback(.success, trigger: item.checked)
            .accessibilityLabel(item.checked ? "סמן כלא נאסף" : "סמן כנאסף")

            NavigationLink(value: ProductRef(code: item.itemCode)) {
                HStack(spacing: 10) {
                    ProductImage(itemCode: item.itemCode, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.itemName)
                            .font(.subheadline.weight(.semibold))
                            .strikethrough(item.checked)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 4) {
                            PriceText(price: item.lineTotal, font: .subheadline, color: item.checked ? .secondary : .priceGreen)
                            if item.quantity > 1 {
                                Text("(\(item.itemPrice.shekel) × \(item.quantity))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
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

/// Brand-colored card at the top of the shopping list: estimated total and how much is in the basket.
private struct CartSummaryCard: View {
    let total: Double
    let units: Int
    let collected: Int
    let lines: Int

    private var progress: Double { lines == 0 ? 0 : Double(collected) / Double(lines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("סה״כ משוער")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    PriceText(price: total, font: .largeTitle, color: .white)
                }
                Spacer()
                Label("\(units) פריטים", systemImage: "cart.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.2), in: Capsule())
            }
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: progress)
                    .tint(.white)
                    .animation(Theme.springy, value: progress)
                Text(collected == lines && lines > 0 ? "הכל בעגלה" : "\(collected) מתוך \(lines) בעגלה")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .shadow(color: Color.brand.opacity(0.3), radius: 12, x: 0, y: 6)
        .environment(\.colorScheme, .dark)
    }
}
