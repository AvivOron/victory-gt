import SwiftUI

struct ProductImage: View {
    let itemCode: String
    var size: CGFloat = 56

    var body: some View {
        AsyncImage(url: AppConfig.productImageURL(itemCode), transaction: Transaction(animation: .easeIn(duration: 0.15))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFit()
            default:
                Image(systemName: "cart")
                    .font(.system(size: size * 0.35))
                    .foregroundStyle(.quaternary)
            }
        }
        .frame(width: size, height: size)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.15)))
    }
}

struct FavouriteButton: View {
    let itemCode: String
    @Environment(AppModel.self) private var model

    var body: some View {
        let isOn = model.favouriteCodes.contains(itemCode)
        Button {
            Task { await model.toggleFavourite(itemCode) }
        } label: {
            Image(systemName: isOn ? "heart.fill" : "heart")
                .font(.title3)
                .foregroundStyle(isOn ? Color.brand : Color.secondary)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(model.pendingCodes.contains(itemCode))
        .accessibilityLabel(isOn ? "הסרה מהמועדפים" : "הוספה למועדפים")
    }
}

/// "Add to list" button that turns into a − qty + stepper once the item is in the cart.
struct CartControl: View {
    let item: CartCandidate
    @Environment(AppModel.self) private var model

    var body: some View {
        let quantity = model.quantityInCart(item.itemCode)
        let pending = model.pendingCodes.contains(item.itemCode)

        Group {
            if quantity == 0 {
                Button {
                    Task { await model.addToCart(item) }
                } label: {
                    Image(systemName: "cart.badge.plus")
                        .font(.title3)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(item.isAvailable ? Color.priceGreen : Color.secondary)
                .accessibilityLabel("הוספה לרשימת הקניות")
            } else {
                HStack(spacing: 6) {
                    Button {
                        Task { await model.decrement(item.itemCode) }
                    } label: {
                        Image(systemName: quantity == 1 ? "trash" : "minus")
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("הפחתה")
                    Text("\(quantity)")
                        .font(.subheadline.monospacedDigit().bold())
                        .frame(minWidth: 18)
                    Button {
                        Task { await model.addToCart(item) }
                    } label: {
                        Image(systemName: "plus")
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("הוספה")
                }
                .padding(.horizontal, 4)
                .background(Color.priceGreen.opacity(0.12), in: Capsule())
                .foregroundStyle(Color.priceGreen)
            }
        }
        .buttonStyle(.borderless)
        .disabled(pending)
        .opacity(pending ? 0.5 : 1)
    }
}

struct PromoBadge: View {
    var text = "מבצע"
    var body: some View {
        Text(text)
            .font(.caption2.bold())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.brand, in: Capsule())
            .foregroundStyle(.white)
    }
}

struct OutOfStockBadge: View {
    var body: some View {
        Text("אזל מהמלאי")
            .font(.caption2.bold())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.gray.opacity(0.2), in: Capsule())
            .foregroundStyle(.secondary)
    }
}

/// Shown on tabs that need Google sign-in.
struct SignInPromptView: View {
    let message: String
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth

    var body: some View {
        ContentUnavailableView {
            Label("צריך להתחבר", systemImage: "person.crop.circle.badge.questionmark")
        } description: {
            Text(message)
        } actions: {
            Button {
                Task { await model.signIn() }
            } label: {
                if auth.isSigningIn {
                    ProgressView()
                } else {
                    Text("התחברות עם Google")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(auth.isSigningIn)
        }
    }
}

/// Category filter used on the prices and promos tabs.
struct CategoryMenu: View {
    @Binding var selection: String?
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            Picker("קטגוריה", selection: $selection) {
                Text("כל הקטגוריות").tag(String?.none)
                ForEach(model.categories) { category in
                    Text("\(category.name) (\(category.total))").tag(String?.some(category.name))
                }
            }
        } label: {
            Image(systemName: selection == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("סינון לפי קטגוריה")
        .task { await model.loadCategories() }
    }
}

struct LoadMoreFooter: View {
    let isLoading: Bool
    let errorMessage: String?
    let retry: () -> Void

    var body: some View {
        if isLoading {
            HStack { Spacer(); ProgressView(); Spacer() }
                .listRowSeparator(.hidden)
        } else if let errorMessage {
            VStack(spacing: 8) {
                Text(errorMessage).font(.footnote).foregroundStyle(.secondary)
                Button("נסה שוב", action: retry)
            }
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)
        }
    }
}

extension View {
    /// Navigation targets shared by every tab's NavigationStack.
    func productDestinations() -> some View {
        navigationDestination(for: Product.self) { ProductDetailView(product: $0) }
            .navigationDestination(for: ProductRef.self) { ProductByCodeView(code: $0.code) }
            .navigationDestination(for: Promo.self) { PromoDetailView(promo: $0) }
    }
}
