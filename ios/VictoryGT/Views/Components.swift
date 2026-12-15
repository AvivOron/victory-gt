import SwiftUI

struct ProductImage: View {
    let itemCode: String
    var size: CGFloat = 56

    var body: some View {
        AsyncImage(url: AppConfig.productImageURL(itemCode), transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFit()
                    .padding(size * 0.06)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            default:
                Image(systemName: "basket")
                    .font(.system(size: size * 0.32, weight: .light))
                    .foregroundStyle(Color.gray.opacity(0.45))
            }
        }
        .frame(width: size, height: size)
        // Product photos have white backgrounds, so keep the tile white in dark mode too.
        .background(Color.white, in: RoundedRectangle(cornerRadius: min(Theme.imageRadius, size * 0.22), style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: min(Theme.imageRadius, size * 0.22), style: .continuous))
    }
}

struct FavouriteButton: View {
    let itemCode: String
    var large = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let isOn = model.favouriteCodes.contains(itemCode)
        Button {
            Task { await model.toggleFavourite(itemCode) }
        } label: {
            Image(systemName: isOn ? "heart.fill" : "heart")
                .font(large ? .title2 : .body.weight(.semibold))
                .foregroundStyle(isOn ? Color.brand : Color.secondary)
                .symbolEffect(.bounce, value: isOn)
                .frame(width: large ? 50 : 34, height: large ? 50 : 34)
                .background(isOn ? Color.brand.opacity(0.12) : Color.primary.opacity(0.05), in: Circle())
                .contentShape(Circle())
                .animation(Theme.springy, value: isOn)
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(.impact(weight: .light), trigger: isOn)
        .disabled(model.pendingCodes.contains(itemCode))
        .accessibilityLabel(isOn ? "הסרה מהמועדפים" : "הוספה למועדפים")
    }
}

/// "Add to list" button that turns into a − qty + stepper once the item is in the cart.
struct CartControl: View {
    let item: CartCandidate
    var large = false
    @Environment(AppModel.self) private var model

    var body: some View {
        let quantity = model.quantityInCart(item.itemCode)
        let pending = model.pendingCodes.contains(item.itemCode)
        let side: CGFloat = large ? 44 : 30

        ZStack {
            if quantity == 0 {
                Button {
                    Task { await model.addToCart(item) }
                } label: {
                    if large {
                        Label("הוספה לרשימה", systemImage: "cart.badge.plus")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20)
                            .frame(height: 50)
                            .background(item.isAvailable ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Color.gray), in: Capsule())
                    } else {
                        Image(systemName: "plus")
                            .font(.body.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(item.isAvailable ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Color.gray.opacity(0.5)), in: Circle())
                            .shadow(color: Color.brand.opacity(item.isAvailable ? 0.3 : 0), radius: 4, y: 2)
                    }
                }
                .contentShape(Capsule())
                .accessibilityLabel("הוספה לרשימת הקניות")
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                HStack(spacing: large ? 10 : 2) {
                    Button {
                        Task { await model.decrement(item.itemCode) }
                    } label: {
                        Image(systemName: quantity == 1 ? "trash" : "minus")
                            .font((large ? Font.body : Font.caption).weight(.bold))
                            .frame(width: side, height: side)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("הפחתה")
                    Text("\(quantity)")
                        .font((large ? Font.title3 : Font.subheadline).monospacedDigit().bold())
                        .contentTransition(.numericText(value: Double(quantity)))
                        .frame(minWidth: large ? 26 : 16)
                    Button {
                        Task { await model.addToCart(item) }
                    } label: {
                        Image(systemName: "plus")
                            .font((large ? Font.body : Font.caption).weight(.bold))
                            .frame(width: side, height: side)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("הוספה")
                }
                .padding(.horizontal, large ? 8 : 2)
                .frame(height: large ? 50 : 34)
                .background(Color.priceGreen.opacity(0.14), in: Capsule())
                .foregroundStyle(Color.priceGreen)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(Theme.springy, value: quantity)
        .buttonStyle(.borderless)
        .sensoryFeedback(trigger: quantity) { old, new in
            new > old ? SensoryFeedback.success : SensoryFeedback.impact(weight: .light)
        }
        .disabled(pending)
        .opacity(pending ? 0.6 : 1)
    }
}

struct PromoBadge: View {
    var text = "מבצע"
    var body: some View {
        Label(text, systemImage: "tag.fill")
            .labelStyle(.titleAndIcon)
            .font(.caption2.weight(.bold))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.brandGradient, in: Capsule())
            .foregroundStyle(.white)
    }
}

struct OutOfStockBadge: View {
    var body: some View {
        Text("אזל מהמלאי")
            .font(.caption2.bold())
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.gray.opacity(0.2), in: Capsule())
            .foregroundStyle(.secondary)
    }
}

/// Price in large rounded digits.
struct PriceText: View {
    let price: Double
    var font: Font = .title3
    var color: Color = .priceGreen

    var body: some View {
        Text(price.shekel)
            .font(font.weight(.bold).monospacedDigit())
            .fontDesign(.rounded)
            .foregroundStyle(color)
            .contentTransition(.numericText(value: price))
            .environment(\.layoutDirection, .leftToRight)
    }
}

/// Shown on tabs that need Google sign-in.
struct SignInPromptView: View {
    let message: String
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "person.crop.circle.badge.checkmark")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 96, height: 96)
                .background(Theme.brandGradient, in: Circle())
                .shadow(color: Color.brand.opacity(0.35), radius: 16, x: 0, y: 8)
            VStack(spacing: 6) {
                Text("צריך להתחבר").font(.title2.bold())
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                Task { await model.signIn() }
            } label: {
                HStack(spacing: 8) {
                    if auth.isSigningIn {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "g.circle.fill")
                    }
                    Text("התחברות עם Google")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 26)
                .frame(height: 50)
                .background(Theme.brandGradient, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(auth.isSigningIn)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.screenBackground)
    }
}

/// Category filter used on the prices and promos tabs: a row of chips under the search bar.
struct CategoryChips: View {
    @Binding var selection: String?
    @Environment(AppModel.self) private var model
    @Namespace private var namespace

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(title: "הכל", value: nil)
                    ForEach(model.categories) { category in
                        chip(title: category.name, value: category.name)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
            }
            .onChange(of: selection) { _, value in
                withAnimation { proxy.scrollTo(value ?? "__all", anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .task { await model.loadCategories() }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
    }

    private func chip(title: String, value: String?) -> some View {
        let isSelected = selection == value
        return Button {
            withAnimation(Theme.springy) { selection = value }
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background {
                    if isSelected {
                        Capsule().fill(Theme.brandGradient)
                            .matchedGeometryEffect(id: "selected", in: namespace)
                    } else {
                        Capsule().fill(Color.cardBackground)
                    }
                }
                .overlay(Capsule().strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.08)))
        }
        .buttonStyle(.plain)
        .id(value ?? "__all")
    }
}

/// Bottom row of a paged list. While it is on screen it asks for the next page, and again each time
/// a page finishes loading, so paging never depends on one row appearing at the right moment.
/// Shows how many items are loaded out of the total.
struct PagingFooter<Item: Identifiable>: View {
    let loader: PagedLoader<Item>
    /// Called by "נסה שוב" when the first page failed; later pages retry in place.
    let reload: () async -> Void

    @State private var isVisible = false

    var body: some View {
        if loader.hasLoaded && !loader.items.isEmpty || loader.errorMessage != nil {
            VStack(spacing: 8) {
                if let errorMessage = loader.errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.secondary)
                    Button("נסה שוב") {
                        Task {
                            if loader.items.isEmpty { await reload() } else { await loader.loadMore() }
                        }
                    }
                } else if loader.canLoadMore {
                    ProgressView()
                }
                if !loader.items.isEmpty {
                    Text("מציג \(loader.items.count.formatted()) מתוך \(loader.total.formatted())")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .onAppear {
                isVisible = true
                loader.requestMore()
            }
            .onDisappear { isVisible = false }
            .onChange(of: loader.isLoading) { _, loading in
                // A page just finished and the footer is still on screen: keep going.
                if !loading && isVisible { loader.requestMore() }
            }
        }
    }
}

extension View {
    /// Navigation targets shared by every tab's NavigationStack.
    func productDestinations() -> some View {
        navigationDestination(for: Product.self) { ProductDetailView(product: $0).scanButton() }
            .navigationDestination(for: ProductRef.self) { ProductByCodeView(code: $0.code).scanButton() }
            .navigationDestination(for: Promo.self) { PromoDetailView(promo: $0).scanButton() }
    }
}
