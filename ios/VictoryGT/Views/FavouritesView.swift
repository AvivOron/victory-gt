import SwiftUI

struct FavouritesView: View {
    enum Scope: String, CaseIterable, Identifiable {
        case mine, household
        var id: String { rawValue }
        var label: String { self == .mine ? "שלי" : "של בני הבית" }
    }

    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth
    @State private var loader = PagedLoader<Product>()
    @State private var scope: Scope = .mine
    @State private var search = ""
    @State private var path = NavigationPath()

    private struct QueryKey: Hashable {
        let scope: Scope
        let codes: Set<String>
        let search: String
    }

    private var key: QueryKey { QueryKey(scope: scope, codes: codes, search: search) }

    private var codes: Set<String> {
        scope == .mine ? model.favouriteCodes : model.householdFavouriteCodes
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if auth.isSignedIn {
                    list
                } else {
                    SignInPromptView(message: "התחבר כדי לשמור מוצרים מועדפים ולקבל מייל כשהם במבצע.")
                }
            }
            .navigationTitle("מועדפים")
            .scanButton()
            .productDestinations()
        }
        .scannerHost(path: $path)
    }

    private var list: some View {
        List {
            Picker("הצג", selection: $scope.animation(Theme.springy)) {
                ForEach(Scope.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: scope)
            .cardRow(vertical: 8)

            if loader.hasLoaded && loader.items.isEmpty && loader.errorMessage == nil {
                ContentUnavailableView(
                    scope == .mine ? "אין מועדפים עדיין" : "אין מועדפים חדשים מבני הבית",
                    systemImage: scope == .mine ? "heart" : "person.2",
                    description: Text(scope == .mine ? "לחץ על הלב ליד מוצר כדי לשמור אותו כאן." : "כאן יופיעו מוצרים שבני הבית שמרו ועדיין אין לך.")
                )
                .cardRow()
            } else if loader.hasLoaded && !loader.items.isEmpty {
                ListCountHeader(text: "\(loader.total.formatted()) מוצרים", systemImage: "heart.fill")
            }

            if !loader.hasLoaded && loader.isLoading && loader.items.isEmpty {
                SkeletonList(count: 4)
            }

            ForEach(loader.items) { product in
                ProductRow(product: product)
                    .navigationRow(product)
                    .cardRow()
                    .task { await loader.loadMoreIfNeeded(current: product) }
            }

            LoadMoreFooter(isLoading: loader.isLoading && !loader.items.isEmpty, errorMessage: loader.errorMessage) {
                Task { await reload() }
            }
        }
        .cardList()
        .animation(.easeInOut(duration: 0.25), value: loader.items.count)
        .searchable(text: $search, prompt: "חיפוש במועדפים")
        .autocorrectionDisabled()
        .refreshable {
            if scope == .mine { await model.loadFavourites() } else { await model.loadHouseholdFavourites() }
            await reload()
        }
        .task(id: scope) {
            if scope == .household { await model.loadHouseholdFavourites() }
        }
        .task(id: key) {
            guard loader.needsLoad(for: key) else { return }
            if !search.isEmpty {
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
            }
            await reload()
        }
    }

    private func reload() async {
        let currentKey = key
        let currentCodes = Array(codes).sorted()
        guard !currentCodes.isEmpty else {
            loader.setEmpty(key: currentKey)
            return
        }
        let query = ProductQuery(search: search.trimmingCharacters(in: .whitespaces), itemCodes: currentCodes, promoFirst: true)
        await loader.reload(key: currentKey) { page in
            let response = try await APIClient.shared.products(query, page: page)
            return PageResult(items: response.products, page: response.page, pages: response.pages, total: response.total)
        }
    }
}
