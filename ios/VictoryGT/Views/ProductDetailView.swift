import Charts
import SwiftUI

struct ProductDetailView: View {
    let product: Product

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if !product.discountPromos.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("מבצעים").font(.title3.bold())
                        ForEach(product.discountPromos) { promo in
                            PromoCard(promo: promo, product: product)
                        }
                    }
                }
                if product.priceHistory.count >= 2 {
                    PriceHistoryChart(points: product.priceHistory)
                }
                details
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(product.itemName)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        VStack(spacing: 14) {
            ProductImage(itemCode: product.itemCode, size: 200)
                .frame(maxWidth: .infinity)
            Text(product.itemName)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            if let manufacturer = product.manufacturerName, !manufacturer.isEmpty {
                Text(manufacturer).font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Text(product.itemPrice.shekel)
                    .font(.largeTitle.bold().monospacedDigit())
                    .foregroundStyle(Color.priceGreen)
                if !product.isAvailable { OutOfStockBadge() }
            }
            HStack(spacing: 16) {
                FavouriteButton(itemCode: product.itemCode)
                CartControl(item: CartCandidate(product))
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("פרטים").font(.title3.bold())
            DetailRow(title: "ברקוד", value: product.itemCode, monospaced: true)
            if let category = product.category, !category.isEmpty {
                DetailRow(title: "קטגוריה", value: category)
            }
            if let quantity = product.quantity, !quantity.isEmpty {
                DetailRow(title: "כמות", value: [quantity, product.unitOfMeasure ?? ""].joined(separator: " ").trimmingCharacters(in: .whitespaces))
            }
            if let updated = product.lastUpdated, !updated.isEmpty {
                DetailRow(title: "עודכן", value: String(updated.prefix(10)))
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DetailRow: View {
    let title: String
    let value: String
    var monospaced = false

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(monospaced ? .body.monospaced() : .body)
                .environment(\.layoutDirection, monospaced ? .leftToRight : .rightToLeft)
                .textSelection(.enabled)
        }
        .font(.subheadline)
    }
}

/// Promo details, same fields as the web app's discount modal.
struct PromoCard: View {
    let promo: Promo
    /// The product the card is shown for (adds savings math and hides it from "other items").
    var product: Product?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(promo.title).font(.headline)
            PromoFacts(promo: promo, unitPrice: product?.itemPrice)

            let others = promo.originalItems.filter { $0.itemCode != product?.itemCode }
            if !others.isEmpty {
                Divider()
                Text("מוצרים נוספים במבצע").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(others.prefix(8)) { item in
                    NavigationLink(value: ProductRef(code: item.itemCode)) {
                        PromoItemRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
                if others.count > 8 {
                    NavigationLink(value: promo) {
                        Text("עוד \(others.count - 8) מוצרים").font(.footnote.bold())
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 14)
                .fill(Color.brand)
                .frame(width: 4)
        }
    }
}

struct PromoFacts: View {
    let promo: Promo
    var unitPrice: Double?

    var body: some View {
        let minQty = promo.minQty.positiveNumber
        let maxQty = promo.maxQty.positiveNumber
        let promoPrice = promo.discountedPrice.positiveNumber
        let minPurchase = promo.minPurchaseAmount.positiveNumber
        let originalForMin = unitPrice.flatMap { price in minQty.map { price * $0 } }
        let savings: Double? = {
            guard let originalForMin, let promoPrice else { return nil }
            let value = originalForMin - promoPrice
            return value > 0 ? value : nil
        }()

        VStack(alignment: .leading, spacing: 4) {
            if let promoPrice { fact("מחיר מבצע", promoPrice.shekel, color: .priceGreen) }
            if let savings { fact("חיסכון", savings.shekel, color: .brand) }
            if let minQty, minQty > 1 { fact("מינימום כמות", minQty.formatted()) }
            if let maxQty { fact("מקסימום כמות", maxQty.formatted()) }
            if let minPurchase { fact("מינימום קנייה", minPurchase.shekel) }
            if !promo.endDay.isEmpty { fact("בתוקף עד", promo.endDay) }
        }
        .font(.subheadline)
    }

    private func fact(_ title: String, _ value: String, color: Color = .primary) -> some View {
        HStack(spacing: 4) {
            Text(title + ":").foregroundStyle(.secondary)
            Text(value).bold().foregroundStyle(color)
        }
    }
}

struct PromoItemRow: View {
    let item: PromoItem

    var body: some View {
        HStack(spacing: 10) {
            ProductImage(itemCode: item.itemCode, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.itemName.isEmpty ? item.itemCode : item.itemName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(item.itemPrice.shekel).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    if !item.isAvailable { OutOfStockBadge() }
                }
            }
            Spacer(minLength: 4)
            CartControl(item: CartCandidate(item))
        }
        .opacity(item.isAvailable ? 1 : 0.55)
        .contentShape(Rectangle())
    }
}

struct PriceHistoryChart: View {
    let points: [PricePoint]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("היסטוריית מחירים").font(.title3.bold())
            Chart(Array(points.enumerated()), id: \.offset) { entry in
                LineMark(
                    x: .value("תאריך", "\(entry.offset)|\(entry.element.shortLabel)"),
                    y: .value("מחיר", entry.element.price)
                )
                .foregroundStyle(Color.brand)
                PointMark(
                    x: .value("תאריך", "\(entry.offset)|\(entry.element.shortLabel)"),
                    y: .value("מחיר", entry.element.price)
                )
                .foregroundStyle(Color.brand)
                .annotation(position: .top) {
                    Text(entry.element.price.shekel).font(.caption2)
                }
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let label = value.as(String.self) {
                            Text(label.split(separator: "|").last.map(String.init) ?? label)
                        }
                    }
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .environment(\.layoutDirection, .leftToRight)
            .frame(height: 200)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Opens a product by barcode (from the scanner or a promo item).
struct ProductByCodeView: View {
    let code: String
    @State private var product: Product?
    @State private var state: LoadState = .loading

    enum LoadState { case loading, loaded, notFound, failed(String) }

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
            case .loaded:
                if let product { ProductDetailView(product: product) }
            case .notFound:
                ContentUnavailableView("לא נמצא מוצר", systemImage: "barcode", description: Text("אין מוצר עם הברקוד \(code) בסניף."))
            case .failed(let message):
                ContentUnavailableView {
                    Label("שגיאה", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("נסה שוב") { Task { await load() } }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        state = .loading
        do {
            if let found = try await APIClient.shared.product(code: code) {
                product = found
                state = .loaded
            } else {
                state = .notFound
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
