import SwiftUI

struct PromosView: View {
    @State private var loader = PagedLoader<Promo>()
    @State private var search = ""
    @State private var category: String?
    @State private var path = NavigationPath()

    private struct QueryKey: Hashable {
        let search: String
        let category: String?
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                CategoryChips(selection: $category)

                if loader.hasLoaded && loader.items.isEmpty && loader.errorMessage == nil {
                    Group {
                        if search.isEmpty {
                            ContentUnavailableView("אין מבצעים פעילים", systemImage: "tag")
                        } else {
                            ContentUnavailableView.search(text: search)
                        }
                    }
                    .cardRow()
                } else if loader.hasLoaded && !loader.items.isEmpty {
                    ListCountHeader(text: "\(loader.total.formatted()) מבצעים", systemImage: "tag")
                }

                if !loader.hasLoaded && loader.isLoading && loader.items.isEmpty {
                    SkeletonList()
                }

                ForEach(loader.items) { promo in
                    PromoRow(promo: promo)
                        .navigationRow(promo)
                        .cardRow()
                        .task { await loader.loadMoreIfNeeded(current: promo) }
                }

                LoadMoreFooter(isLoading: loader.isLoading && !loader.items.isEmpty, errorMessage: loader.errorMessage) {
                    Task { await reload() }
                }
            }
            .cardList()
            .animation(.easeInOut(duration: 0.25), value: loader.items.count)
            .navigationTitle("מבצעים")
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "חיפוש מבצע או מוצר")
            .autocorrectionDisabled()
            .refreshable { await reload() }
            .task(id: QueryKey(search: search, category: category)) {
                guard loader.needsLoad(for: QueryKey(search: search, category: category)) else { return }
                if !search.isEmpty {
                    try? await Task.sleep(for: .milliseconds(350))
                    guard !Task.isCancelled else { return }
                }
                await reload()
            }
            .scanButton()
            .productDestinations()
        }
        .scannerHost(path: $path)
    }

    private func reload() async {
        let currentSearch = search.trimmingCharacters(in: .whitespaces)
        let currentCategory = category
        await loader.reload(key: QueryKey(search: search, category: category)) { page in
            let response = try await APIClient.shared.promos(search: currentSearch, category: currentCategory, page: page)
            return PageResult(items: response.promos, page: response.page, pages: response.pages, total: response.total)
        }
    }
}

struct PromoRow: View {
    let promo: Promo

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack(alignment: .bottomTrailing) {
                if let first = promo.originalItems.first {
                    ProductImage(itemCode: first.itemCode, size: 78)
                } else {
                    Image(systemName: "tag.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                        .frame(width: 78, height: 78)
                        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: Theme.imageRadius, style: .continuous))
                }
                if promo.originalItems.count > 1 {
                    Text("+\(promo.originalItems.count - 1)")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.65), in: Capsule())
                        .padding(4)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(promo.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    if let price = promo.discountedPrice.positiveNumber {
                        PriceText(price: price, font: .headline, color: .brand)
                    }
                    if let minQty = promo.minQty.positiveNumber, minQty > 1 {
                        Text("ב-\(minQty.formatted()) יח׳")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.brand.opacity(0.1), in: Capsule())
                            .foregroundStyle(Color.brand)
                    }
                }
                if !promo.endDay.isEmpty {
                    Label("עד \(promo.endDay)", systemImage: "calendar")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
            Image(systemName: "chevron.left")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .card()
    }
}

struct PromoDetailView: View {
    let promo: Promo

    var body: some View {
        List {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "tag.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Text(promo.title).font(.title3.bold())
                }
                PromoFacts(promo: promo)
            }
            .card(padding: 16)
            .cardRow(vertical: 10)

            Section {
                if promo.originalItems.isEmpty {
                    Text("לא נמצאו מוצרים מהמבצע בסניף")
                        .foregroundStyle(.secondary)
                        .cardRow()
                }
                ForEach(promo.originalItems) { item in
                    PromoItemRow(item: item)
                        .card()
                        .navigationRow(ProductRef(code: item.itemCode))
                        .cardRow(vertical: 4)
                }
            } header: {
                Text("מוצרים במבצע (\(promo.originalItems.count))")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }
        }
        .cardList()
        .navigationTitle("מבצע")
        .navigationBarTitleDisplayMode(.inline)
    }
}
