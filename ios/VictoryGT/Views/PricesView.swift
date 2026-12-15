import SwiftUI

struct PricesView: View {
    @Environment(AppModel.self) private var model
    @State private var loader = PagedLoader<Product>()
    @State private var path = NavigationPath()
    @State private var search = ""
    @State private var category: String?
    @State private var sort: ProductSort = .name
    @State private var ascending = true
    @State private var showScanner = false
    @State private var showRecipe = false
    @State private var showAccount = false

    private var query: ProductQuery {
        ProductQuery(search: search.trimmingCharacters(in: .whitespaces), category: category, sort: sort, ascending: ascending)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if loader.hasLoaded && loader.items.isEmpty && loader.errorMessage == nil {
                    ContentUnavailableView.search(text: search)
                        .listRowSeparator(.hidden)
                } else if loader.hasLoaded && !loader.items.isEmpty {
                    Text("\(loader.total.formatted()) מוצרים")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                }

                ForEach(loader.items) { product in
                    NavigationLink(value: product) {
                        ProductRow(product: product)
                    }
                    .task { await loader.loadMoreIfNeeded(current: product) }
                }

                LoadMoreFooter(isLoading: loader.isLoading, errorMessage: loader.errorMessage) {
                    Task { await reload() }
                }
            }
            .listStyle(.plain)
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
                    Button { showAccount = true } label: { Image(systemName: "person.crop.circle") }
                        .accessibilityLabel("חשבון")
                    Button { showRecipe = true } label: { Image(systemName: "frying.pan") }
                        .accessibilityLabel("מתכונים")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showScanner = true } label: { Image(systemName: "barcode.viewfinder") }
                        .accessibilityLabel("סריקת ברקוד")
                    sortMenu
                    CategoryMenu(selection: $category)
                }
            }
            .productDestinations()
        }
        .sheet(isPresented: $showScanner) {
            BarcodeScannerSheet { code in
                showScanner = false
                path.append(ProductRef(code: code))
            }
            .appEnvironment(model)
        }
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
            Image(systemName: "arrow.up.arrow.down")
        }
        .accessibilityLabel("מיון")
    }

    private func reload() async {
        let current = self.query
        await loader.reload(key: current) { page in
            let response = try await APIClient.shared.products(current, page: page)
            return PageResult(items: response.products, page: response.page, pages: response.pages, total: response.total)
        }
    }
}
