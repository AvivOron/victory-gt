import SwiftUI

struct ProductRow: View {
    let product: Product

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ProductImage(itemCode: product.itemCode, size: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text(product.itemName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let manufacturer = product.manufacturerName, !manufacturer.isEmpty {
                    Text(manufacturer)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    Text(product.itemPrice.shekel)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Color.priceGreen)
                    if !product.discountPromos.isEmpty { PromoBadge() }
                    if !product.isAvailable { OutOfStockBadge() }
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 2) {
                FavouriteButton(itemCode: product.itemCode)
                CartControl(item: CartCandidate(product))
            }
        }
        .padding(.vertical, 4)
        .opacity(product.isAvailable ? 1 : 0.55)
    }
}
