import Observation

struct PageResult<Item> {
    let items: [Item]
    let page: Int
    let pages: Int
    let total: Int
}

/// Infinite-scroll loader over the web app's 20-per-page API.
@MainActor
@Observable
final class PagedLoader<Item: Identifiable> {
    typealias Fetch = (Int) async throws -> PageResult<Item>

    private(set) var items: [Item] = []
    private(set) var total = 0
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?

    @ObservationIgnored private var fetch: Fetch?
    @ObservationIgnored private var page = 0
    @ObservationIgnored private var pages = 1
    @ObservationIgnored private var generation = 0
    /// Identifies the query behind the current items, so coming back to a tab doesn't reload it.
    @ObservationIgnored private var loadedKey: AnyHashable?

    var canLoadMore: Bool { page < pages }

    /// True when `key` differs from what is already shown (or the last load failed).
    func needsLoad(for key: AnyHashable) -> Bool {
        key != loadedKey || errorMessage != nil || !hasLoaded
    }

    func reload(key: AnyHashable? = nil, _ fetch: @escaping Fetch) async {
        loadedKey = key
        self.fetch = fetch
        generation += 1
        page = 0
        pages = 1
        isLoading = false
        await loadMore(replacing: true)
    }

    /// Show an empty result without calling the server (e.g. no favourites yet).
    func setEmpty(key: AnyHashable? = nil) {
        loadedKey = key
        generation += 1
        fetch = nil
        items = []
        total = 0
        page = 0
        pages = 0
        isLoading = false
        hasLoaded = true
        errorMessage = nil
    }

    /// Called when a row appears: asks for the next page once the last row is on screen.
    func loadMoreIfNeeded(current item: Item) {
        guard item.id == items.last?.id else { return }
        requestMore()
    }

    /// Starts loading the next page if there is one and nothing is loading.
    /// The request runs in its own task, not in the view's `.task`, so a view
    /// redrawing, scrolling away or changing its task id can't cancel it midway.
    func requestMore() {
        guard fetch != nil, !isLoading, page < pages, errorMessage == nil else { return }
        Task { await self.loadMore() }
    }

    func loadMore(replacing: Bool = false) async {
        guard let fetch, !isLoading, page < pages else { return }
        let token = generation
        isLoading = true
        defer { if token == generation { isLoading = false } }

        do {
            let result = try await fetch(page + 1)
            guard token == generation else { return }
            if replacing {
                items = result.items
            } else {
                let existing = Set(items.map(\.id))
                items += result.items.filter { !existing.contains($0.id) }
            }
            page = result.page
            pages = result.pages
            total = result.total
            errorMessage = nil
            hasLoaded = true
        } catch {
            guard token == generation else { return }
            if Task.isCancelled {
                // The screen went away mid-load; load again next time it appears.
                if replacing { loadedKey = nil }
                return
            }
            if replacing { items = [] }
            errorMessage = error.localizedDescription
            hasLoaded = true
        }
    }
}
