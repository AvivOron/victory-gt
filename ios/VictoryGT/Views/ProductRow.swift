import SwiftUI

/// Product card used in the prices and favourites lists.
struct ProductRow: View {
    let product: Product
    /// False inside a Form, where the row already sits on a card.
    var inCard = true

    private var subtitle: String {
        var parts: [String] = []
        if let manufacturer = product.manufacturerName, !manufacturer.isEmpty { parts.append(manufacturer) }
        if let quantity = product.quantity, !quantity.isEmpty, quantity != "0" {
            let unit = product.unitOfMeasure ?? ""
            parts.append([quantity, unit].joined(separator: " ").trimmingCharacters(in: .whitespaces))
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Group {
            if inCard {
                row.card()
            } else {
                row.padding(.vertical, 4)
            }
        }
        .saturation(product.isAvailable ? 1 : 0.2)
        .opacity(product.isAvailable ? 1 : 0.7)
    }

    private var row: some View {
        HStack(alignment: .center, spacing: 12) {
            ProductImage(itemCode: product.itemCode, size: 78)
                .overlay(alignment: .topLeading) {
                    if !product.discountPromos.isEmpty {
                        Image(systemName: "tag.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Theme.brandGradient, in: Circle())
                            .offset(y: -6)
                    }
                }

            VStack(alignment: .leading, spacing: 5) {
                Text(product.itemName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    PriceText(price: product.itemPrice, font: .headline)
                    if let promo = product.discountPromos.first {
                        PromoBadge(text: promo.shortLabel)
                    }
                    if !product.isAvailable { OutOfStockBadge() }
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 10) {
                FavouriteButton(itemCode: product.itemCode)
                CartControl(item: CartCandidate(product))
            }
        }
    }
}

extension Promo {
    /// Short chip text, such as "2 ב-₪20" or "₪9.90", falling back to "מבצע".
    var shortLabel: String {
        guard let price = discountedPrice.positiveNumber else { return "מבצע" }
        if let qty = minQty.positiveNumber, qty > 1 {
            return "\(qty.formatted()) ב-\(price.shekel)"
        }
        return price.shekel
    }
}
