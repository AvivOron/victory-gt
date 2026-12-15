import SwiftUI

struct PromosView: View {
    @State private var loader = PagedLoader<Promo>()
    @State private var search = ""
    @State private var category: String?

    private struct QueryKey: Hashable {
        let search: String
        let category: String?
    }

    var body: some View {
        NavigationStack {
            List {
                if loader.hasLoaded && loader.items.isEmpty && loader.errorMessage == nil {
                    ContentUnavailableView("אין מבצעים פעילים", systemImage: "tag")
                        .listRowSeparator(.hidden)
                } else if loader.hasLoaded && !loader.items.isEmpty {
                    Text("\(loader.total.formatted()) מבצעים")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                }

                ForEach(loader.items) { promo in
                    NavigationLink(value: promo) {
                        PromoRow(promo: promo)
                    }
                    .task { await loader.loadMoreIfNeeded(current: promo) }
                }

                LoadMoreFooter(isLoading: loader.isLoading, errorMessage: loader.errorMessage) {
                    Task { await reload() }
                }
            }
            .listStyle(.plain)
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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CategoryMenu(selection: $category)
                }
            }
            .productDestinations()
        }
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
        HStack(alignment: .top, spacing: 12) {
            if let first = promo.originalItems.first {
                ProductImage(itemCode: first.itemCode, size: 52)
            } else {
                Image(systemName: "tag.fill")
                    .font(.title2)
                    .foregroundStyle(Color.brand)
                    .frame(width: 52, height: 52)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(promo.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 10) {
                    if let price = promo.discountedPrice.positiveNumber {
                        Text(price.shekel).font(.subheadline.bold().monospacedDigit()).foregroundStyle(Color.priceGreen)
                    }
                    if let minQty = promo.minQty.positiveNumber, minQty > 1 {
                        Text("ב-\(minQty.formatted()) יח׳").font(.caption).foregroundStyle(.secondary)
                    }
                    if promo.originalItems.count > 1 {
                        Text("\(promo.originalItems.count) מוצרים").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !promo.endDay.isEmpty {
                    Text("עד \(promo.endDay)").font(.caption2).foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct PromoDetailView: View {
    let promo: Promo

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(promo.title).font(.title3.bold())
                    PromoFacts(promo: promo)
                }
                .padding(.vertical, 4)
            }
            Section("מוצרים במבצע (\(promo.originalItems.count))") {
                if promo.originalItems.isEmpty {
                    Text("לא נמצאו מוצרים מהמבצע בסניף").foregroundStyle(.secondary)
                }
                ForEach(promo.originalItems) { item in
                    NavigationLink(value: ProductRef(code: item.itemCode)) {
                        PromoItemRow(item: item)
                    }
                }
            }
        }
        .navigationTitle("מבצע")
        .navigationBarTitleDisplayMode(.inline)
    }
}
