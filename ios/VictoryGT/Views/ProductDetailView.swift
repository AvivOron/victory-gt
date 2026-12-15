import Charts
import SwiftUI

struct ProductDetailView: View {
    let product: Product

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if !product.discountPromos.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "מבצעים", systemImage: "tag.fill")
                        ForEach(product.discountPromos) { promo in
                            PromoCard(promo: promo, product: product)
                        }
                    }
                }
                if product.priceHistory.count >= 2 {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "היסטוריית מחירים", systemImage: "chart.xyaxis.line")
                        PriceHistoryChart(points: product.priceHistory)
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(title: "פרטים", systemImage: "info.circle.fill")
                    details
                }
            }
            .padding()
        }
        .background(Color.screenBackground)
        .navigationTitle(product.itemName)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Change between the last two prices in the history, if any.
    private var priceChange: Double? {
        let points = product.priceHistory
        guard points.count >= 2 else { return nil }
        let change = points[points.count - 1].price - points[points.count - 2].price
        return abs(change) >= 0.01 ? change : nil
    }

    private var header: some View {
        VStack(spacing: 16) {
            ProductImage(itemCode: product.itemCode, size: 220)
                .shadow(color: .black.opacity(0.1), radius: 18, x: 0, y: 8)
                .padding(.top, 6)

            VStack(spacing: 8) {
                if let category = product.category, !category.isEmpty {
                    Text(category)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.brand)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.brand.opacity(0.1), in: Capsule())
                }
                Text(product.itemName)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                if let manufacturer = product.manufacturerName, !manufacturer.isEmpty {
                    Text(manufacturer).font(.subheadline).foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    PriceText(price: product.itemPrice, font: .largeTitle)
                    if !product.isAvailable { OutOfStockBadge() }
                }
                if let change = priceChange {
                    Label(
                        change < 0 ? "ירד ב-\(abs(change).shekel)" : "עלה ב-\(change.shekel)",
                        systemImage: change < 0 ? "arrow.down.right" : "arrow.up.right"
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(change < 0 ? Color.priceGreen : Color.brand)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((change < 0 ? Color.priceGreen : Color.brand).opacity(0.12), in: Capsule())
                }
            }

            HStack(spacing: 12) {
                CartControl(item: CartCandidate(product), large: true)
                FavouriteButton(itemCode: product.itemCode, large: true)
            }
        }
        .frame(maxWidth: .infinity)
        .card(padding: 20)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            DetailRow(title: "ברקוד", value: product.itemCode, monospaced: true)
            if let category = product.category, !category.isEmpty {
                Divider()
                DetailRow(title: "קטגוריה", value: category)
            }
            if let quantity = product.quantity, !quantity.isEmpty {
                Divider()
                DetailRow(title: "כמות", value: [quantity, product.unitOfMeasure ?? ""].joined(separator: " ").trimmingCharacters(in: .whitespaces))
            }
            if let updated = product.lastUpdated, !updated.isEmpty {
                Divider()
                DetailRow(title: "עודכן", value: String(updated.prefix(10)))
            }
        }
        .card(padding: 16)
    }
}

/// Bold section heading with a small brand-colored icon.
struct SectionTitle: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label {
            Text(title).font(.title3.bold())
        } icon: {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.brand)
        }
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "tag.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(promo.title)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
            }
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
                        Label("עוד \(others.count - 8) מוצרים", systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                            .font(.footnote.bold())
                    }
                }
            }
        }
        .card(padding: 16)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Color.brand.opacity(0.25), lineWidth: 1)
        )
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

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            if let promoPrice { fact("מחיר מבצע", promoPrice.shekel, color: .priceGreen) }
            if let savings { fact("חיסכון", savings.shekel, color: .brand) }
            if let minQty, minQty > 1 { fact("מינימום כמות", minQty.formatted()) }
            if let maxQty { fact("מקסימום כמות", maxQty.formatted()) }
            if let minPurchase { fact("מינימום קנייה", minPurchase.shekel) }
            if !promo.endDay.isEmpty { fact("בתוקף עד", promo.endDay) }
        }
    }

    private func fact(_ title: String, _ value: String, color: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.bold().monospacedDigit())
                .fontDesign(.rounded)
                .foregroundStyle(color)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                    PriceText(price: item.itemPrice, font: .footnote, color: .secondary)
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
            Chart(Array(points.enumerated()), id: \.offset) { entry in
                LineMark(
                    x: .value("תאריך", "\(entry.offset)|\(entry.element.shortLabel)"),
                    y: .value("מחיר", entry.element.price)
                )
                .foregroundStyle(Color.brand)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                PointMark(
                    x: .value("תאריך", "\(entry.offset)|\(entry.element.shortLabel)"),
                    y: .value("מחיר", entry.element.price)
                )
                .foregroundStyle(Color.brand)
                .symbolSize(70)
                .annotation(position: .top) {
                    Text(entry.element.price.shekel).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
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
        .card(padding: 16)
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
