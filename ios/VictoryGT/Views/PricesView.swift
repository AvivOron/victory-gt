import SwiftUI

struct PricesView: View {
    @Environment(AppModel.self) private var model
    @State private var loader = PagedLoader<Product>()
    @State private var lastUpdated: Date?
    @State private var path = NavigationPath()
    @State private var search = ""
    @State private var category: String?
    @State private var sort: ProductSort = .name
    @State private var ascending = true
    @State private var showRecipe = false
    @State private var showAccount = false

    private var query: ProductQuery {
        ProductQuery(search: search.trimmingCharacters(in: .whitespaces), category: category, sort: sort, ascending: ascending)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                CategoryChips(selection: $category)

                if loader.hasLoaded && loader.items.isEmpty && loader.errorMessage == nil {
                    Group {
                        if search.isEmpty {
                            ContentUnavailableView("אין מוצרים בקטגוריה", systemImage: "basket")
                        } else {
                            ContentUnavailableView.search(text: search)
                        }
                    }
                    .cardRow()
                } else if loader.hasLoaded && !loader.items.isEmpty {
                    ListCountHeader(text: countHeaderText, systemImage: "basket")
                }

                if !loader.hasLoaded && loader.isLoading && loader.items.isEmpty {
                    SkeletonList()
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
            .navigationTitle("מחירון")
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "שם מוצר, ברקוד או יצרן")
            .autocorrectionDisabled()
            .refreshable { await reload() }
            .task(id: query) {
                guard loader.needsLoad(for: query) else { return }
                // Debounce typing.
                if !search.isEmpty {
                    try? await Task.sleep(for: .milliseconds(350))
                    guard !Task.isCancelled else { return }
                }
                await reload()
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { showAccount = true } label: { Image(systemName: "person.crop.circle.fill").symbolRenderingMode(.hierarchical) }
                        .accessibilityLabel("חשבון")
                    Button { showRecipe = true } label: { Image(systemName: "frying.pan") }
                        .accessibilityLabel("מתכונים")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ScanToolbarButton()
                    sortMenu
                }
            }
            .productDestinations()
        }
        .scannerHost(path: $path)
        .sheet(isPresented: $showRecipe) { RecipeView().appEnvironment(model) }
        .sheet(isPresented: $showAccount) { AccountView().appEnvironment(model) }
    }

    private var sortMenu: some View {
        Menu {
            Picker("מיון", selection: $sort) {
                ForEach(ProductSort.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            Picker("כיוון", selection: $ascending) {
                Text("עולה").tag(true)
                Text("יורד").tag(false)
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down.circle")
        }
        .accessibilityLabel("מיון")
    }

    /// "18,533 מוצרים · עודכן היום 13:40"; the time is left out until the API sends it.
    private var countHeaderText: String {
        let count = "\(loader.total.formatted()) מוצרים"
        guard let lastUpdated else { return count }
        let time = lastUpdated.formatted(date: .omitted, time: .shortened)
        let day: String
        if Calendar.current.isDateInToday(lastUpdated) {
            day = "היום"
        } else if Calendar.current.isDateInYesterday(lastUpdated) {
            day = "אתמול"
        } else {
            day = lastUpdated.formatted(.dateTime.day().month(.twoDigits))
        }
        return "\(count) · עודכן \(day) \(time)"
    }

    private func reload() async {
        let current = self.query
        await loader.reload(key: current) { page in
            let response = try await APIClient.shared.products(current, page: page)
            if let date = response.lastUpdatedDate {
                await MainActor.run { lastUpdated = date }
            }
            return PageResult(items: response.products, page: response.page, pages: response.pages, total: response.total)
        }
    }
}
