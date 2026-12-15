import Foundation

enum APIError: LocalizedError {
    case unauthorized
    case server(status: Int, message: String?)
    case decoding
    case network

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "צריך להתחבר עם Google"
        case .server(_, let message): return message ?? "שגיאה בשרת"
        case .decoding: return "התקבל מידע לא צפוי מהשרת"
        case .network: return "בעיה בחיבור לשרת"
        }
    }
}

enum ProductSort: String, CaseIterable, Identifiable {
    case name = "item_name", price = "item_price", manufacturer = "manufacturer_name", code = "item_code"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .name: return "שם"
        case .price: return "מחיר"
        case .manufacturer: return "יצרן"
        case .code: return "ברקוד"
        }
    }
}

struct ProductQuery: Hashable {
    var search = ""
    var category: String?
    var sort: ProductSort = .name
    var ascending = true
    var itemCodes: [String] = []
    var promoFirst = false
}

/// The session cookie handed over by /api/mobile/session.
struct SessionCookie: Codable, Equatable {
    let name: String
    var value: String
    var header: String { "\(name)=\(value)" }
}

/// Talks to the existing Next.js API routes. Signed-in calls send the NextAuth
/// session token as a cookie, exactly like the browser does.
@MainActor
final class APIClient {
    static let shared = APIClient()

    var sessionCookie: SessionCookie? {
        didSet {
            guard oldValue != sessionCookie else { return }
            if let sessionCookie, let data = try? JSONEncoder().encode(sessionCookie) {
                Keychain.save(data, account: Keychain.sessionAccount)
            } else {
                Keychain.delete(account: Keychain.sessionAccount)
            }
        }
    }

    private let session: URLSession
    private let decoder = JSONDecoder()

    private init() {
        let config = URLSessionConfiguration.default
        // We manage the session cookie ourselves so it survives in the Keychain.
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)

        if let data = Keychain.load(account: Keychain.sessionAccount),
           let cookie = try? JSONDecoder().decode(SessionCookie.self, from: data) {
            sessionCookie = cookie
        }
    }

    // MARK: - Public data

    func products(_ query: ProductQuery, page: Int) async throws -> ProductsResponse {
        var items = [
            URLQueryItem(name: "q", value: query.search),
            URLQueryItem(name: "category", value: query.category ?? ""),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "sort", value: query.sort.rawValue),
            URLQueryItem(name: "dir", value: query.ascending ? "asc" : "desc"),
        ]
        if query.promoFirst { items.append(URLQueryItem(name: "promoFirst", value: "1")) }
        items += query.itemCodes.map { URLQueryItem(name: "itemCode", value: $0) }
        return try await get("api/products", query: items)
    }

    /// Exact barcode lookup. Also tries the code without leading zeros.
    func product(code: String) async throws -> Product? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        var codes = [trimmed]
        let noZeros = String(trimmed.drop(while: { $0 == "0" }))
        if !noZeros.isEmpty && noZeros != trimmed { codes.append(noZeros) }
        let response = try await products(ProductQuery(itemCodes: codes), page: 1)
        for candidate in codes {
            if let match = response.products.first(where: { $0.itemCode == candidate }) { return match }
        }
        return response.products.first
    }

    func promos(search: String, category: String?, page: Int) async throws -> PromosResponse {
        try await get("api/promos", query: [
            URLQueryItem(name: "q", value: search),
            URLQueryItem(name: "category", value: category ?? ""),
            URLQueryItem(name: "page", value: String(page)),
        ])
    }

    func categories() async throws -> [CategoryOption] {
        let response: CategoriesResponse = try await get("api/categories")
        return response.categories
    }

    func recipe(url: String?, text: String?) async throws -> RecipeResponse {
        var body: [String: Any] = [:]
        if let url, !url.isEmpty { body["url"] = url }
        if let text, !text.isEmpty { body["text"] = text }
        let data = try await send("api/recipe", method: "POST", body: body, allowErrorBody: true)
        guard let response = try? decoder.decode(RecipeResponse.self, from: data) else { throw APIError.decoding }
        return response
    }

    // MARK: - Signed-in data

    func authSession() async throws -> SessionUser? {
        let response: AuthSessionResponse = try await get("api/auth/session")
        return response.user
    }

    func favourites() async throws -> [String] {
        let response: FavouritesResponse = try await get("api/favourites")
        return response.favourites
    }

    func householdFavourites() async throws -> [String] {
        let response: FavouritesResponse = try await get("api/favourites/household")
        return response.favourites
    }

    func setFavourite(_ itemCode: String, on: Bool) async throws {
        _ = try await send("api/favourites", method: on ? "POST" : "DELETE", body: ["itemCode": itemCode])
    }

    func shoppingList() async throws -> [CartItem] {
        let response: ShoppingListResponse = try await get("api/shopping-list")
        return response.items
    }

    func addToCart(_ item: CartCandidate) async throws {
        var body: [String: Any] = ["itemCode": item.itemCode, "itemName": item.itemName, "itemPrice": item.itemPrice]
        if let category = item.category { body["itemCategory"] = category }
        _ = try await send("api/shopping-list", method: "POST", body: body)
    }

    /// Lowers the quantity by one, or removes the line when `removeAll` is true.
    func removeFromCart(_ itemCode: String, removeAll: Bool = false) async throws {
        _ = try await send("api/shopping-list", method: "DELETE", body: ["itemCode": itemCode, "force": removeAll])
    }

    func setChecked(_ itemCode: String, checked: Bool) async throws {
        _ = try await send("api/shopping-list", method: "PATCH", body: ["itemCode": itemCode, "checked": checked])
    }

    func setNote(_ itemCode: String, note: String) async throws {
        _ = try await send("api/shopping-list", method: "PUT", body: ["itemCode": itemCode, "note": note])
    }

    func household() async throws -> Household? {
        let response: HouseholdResponse = try await get("api/household")
        return response.household
    }

    func joinHousehold(code: String) async throws -> Household {
        let data = try await send("api/household", method: "POST", body: ["inviteCode": code], allowErrorBody: true)
        guard let response = try? decoder.decode(HouseholdResponse.self, from: data) else { throw APIError.decoding }
        if let household = response.household { return household }
        throw APIError.server(status: 400, message: response.error)
    }

    func emailRecipe(_ recipe: String, title: String) async throws {
        _ = try await send("api/recipe/email", method: "POST", body: ["recipe": recipe, "title": title])
    }

    // MARK: - Plumbing

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let data = try await send(path, method: "GET", query: query)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }

    /// - Parameter allowErrorBody: return the body of 4xx responses (other than 401) instead of throwing,
    ///   for routes whose error JSON we want to show.
    @discardableResult
    private func send(
        _ path: String,
        method: String,
        query: [URLQueryItem] = [],
        body: [String: Any]? = nil,
        allowErrorBody: Bool = false
    ) async throws -> Data {
        guard var components = URLComponents(url: AppConfig.baseURL.appending(path: path), resolvingAgainstBaseURL: false) else {
            throw APIError.network
        }
        if !query.isEmpty { components.queryItems = query }
        guard let url = components.url else { throw APIError.network }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let sessionCookie {
            request.setValue(sessionCookie.header, forHTTPHeaderField: "Cookie")
            // Signed-in responses differ per user; never serve them from a shared cache.
            request.cachePolicy = .reloadIgnoringLocalCacheData
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.network
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.network }

        refreshSessionCookie(from: http, url: url)

        if http.statusCode == 401 { throw APIError.unauthorized }
        if (200..<300).contains(http.statusCode) { return data }
        if allowErrorBody && (400..<500).contains(http.statusCode) { return data }
        let message = (try? decoder.decode(ErrorResponse.self, from: data))?.error
        throw APIError.server(status: http.statusCode, message: message)
    }

    /// NextAuth re-issues the session token (with a later expiry) on /api/auth/session.
    private func refreshSessionCookie(from response: HTTPURLResponse, url: URL) {
        guard let current = sessionCookie else { return }
        var fields: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            if let key = key as? String, let value = value as? String { fields[key] = value }
        }
        guard fields.keys.contains(where: { $0.caseInsensitiveCompare("Set-Cookie") == .orderedSame }) else { return }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
        if let fresh = cookies.first(where: { $0.name == current.name }), !fresh.value.isEmpty, fresh.value != current.value {
            sessionCookie = SessionCookie(name: current.name, value: fresh.value)
        }
    }
}
