import Foundation

struct PricePoint: Decodable, Hashable {
    let price: Double
    let date: String

    enum CodingKeys: String, CodingKey { case price, date }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        price = c.lossyDouble(.price) ?? 0
        date = c.lossyString(.date) ?? ""
    }

    /// "2026-11-20T08:00:00Z" -> "20/11"
    var shortLabel: String {
        let day = String(date.prefix(10))
        let parts = day.split(separator: "-")
        guard parts.count == 3 else { return day }
        return "\(parts[2])/\(parts[1])"
    }
}

/// A product inside a promo (smaller than a full Product).
struct PromoItem: Decodable, Identifiable, Hashable {
    let itemCode: String
    let itemName: String
    let itemPrice: Double
    let category: String?
    let isAvailable: Bool

    var id: String { itemCode }

    enum CodingKeys: String, CodingKey {
        case itemCode = "item_code", itemName = "item_name", itemPrice = "item_price"
        case category, isAvailable = "is_available"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemCode = c.lossyString(.itemCode) ?? ""
        itemName = c.lossyString(.itemName) ?? ""
        itemPrice = c.lossyDouble(.itemPrice) ?? 0
        category = c.lossyString(.category)
        isAvailable = c.lossyBool(.isAvailable) ?? true
    }
}

struct Promo: Decodable, Identifiable, Hashable {
    let promotionId: String
    let description: String
    let discountRate: String
    let minQty: String
    let maxQty: String
    let minPurchaseAmount: String
    let discountedPrice: String
    let startDate: String
    let endDate: String
    let originalItems: [PromoItem]

    var id: String { promotionId }

    var title: String { description.isEmpty ? "מבצע #\(promotionId)" : description }
    var endDay: String { String(endDate.prefix(10)) }

    enum CodingKeys: String, CodingKey {
        case promotionId = "promotion_id", description, discountRate = "discount_rate"
        case minQty = "min_qty", maxQty = "max_qty", minPurchaseAmount = "min_purchase_amount"
        case discountedPrice = "discounted_price", startDate = "start_date", endDate = "end_date"
        case originalItems = "original_items"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        promotionId = c.lossyString(.promotionId) ?? UUID().uuidString
        description = (c.lossyString(.description) ?? "").trimmingCharacters(in: .whitespaces)
        discountRate = c.lossyString(.discountRate) ?? ""
        minQty = c.lossyString(.minQty) ?? ""
        maxQty = c.lossyString(.maxQty) ?? ""
        minPurchaseAmount = c.lossyString(.minPurchaseAmount) ?? ""
        discountedPrice = c.lossyString(.discountedPrice) ?? ""
        startDate = c.lossyString(.startDate) ?? ""
        endDate = c.lossyString(.endDate) ?? ""
        originalItems = c.lossyArray(PromoItem.self, .originalItems)
    }
}

struct Product: Decodable, Identifiable, Hashable {
    let itemCode: String
    let itemName: String
    let itemPrice: Double
    let unitOfMeasure: String?
    let quantity: String?
    let category: String?
    let manufacturerName: String?
    let lastUpdated: String?
    let isAvailable: Bool
    let discountPromos: [Promo]
    let priceHistory: [PricePoint]

    var id: String { itemCode }

    enum CodingKeys: String, CodingKey {
        case itemCode = "item_code", itemName = "item_name", itemPrice = "item_price"
        case unitOfMeasure = "unit_of_measure", quantity, category
        case manufacturerName = "manufacturer_name", lastUpdated = "last_updated"
        case isAvailable = "is_available", discountPromos = "discount_promos", priceHistory = "price_history"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemCode = c.lossyString(.itemCode) ?? ""
        itemName = c.lossyString(.itemName) ?? ""
        itemPrice = c.lossyDouble(.itemPrice) ?? 0
        unitOfMeasure = c.lossyString(.unitOfMeasure)
        quantity = c.lossyString(.quantity)
        category = c.lossyString(.category)
        manufacturerName = c.lossyString(.manufacturerName)
        lastUpdated = c.lossyString(.lastUpdated)
        isAvailable = c.lossyBool(.isAvailable) ?? true
        discountPromos = c.lossyArray(Promo.self, .discountPromos)
        priceHistory = c.lossyArray(PricePoint.self, .priceHistory)
    }
}

/// What the cart needs to add an item; built from a Product or a PromoItem.
struct CartCandidate {
    let itemCode: String
    let itemName: String
    let itemPrice: Double
    let category: String?
    let isAvailable: Bool

    init(_ product: Product) {
        itemCode = product.itemCode; itemName = product.itemName; itemPrice = product.itemPrice
        category = product.category; isAvailable = product.isAvailable
    }

    init(_ item: PromoItem) {
        itemCode = item.itemCode; itemName = item.itemName; itemPrice = item.itemPrice
        category = item.category; isAvailable = item.isAvailable
    }

    init(_ item: CartItem) {
        itemCode = item.itemCode; itemName = item.itemName; itemPrice = item.itemPrice
        category = item.category; isAvailable = true
    }
}

struct CartItem: Decodable, Identifiable, Hashable {
    let itemCode: String
    var itemName: String
    var itemPrice: Double
    var quantity: Int
    var checked: Bool
    var category: String?
    var note: String?
    var promoLabel: String?

    var id: String { itemCode }
    var lineTotal: Double { itemPrice * Double(quantity) }

    enum CodingKeys: String, CodingKey {
        case itemCode = "item_code", itemName = "item_name", itemPrice = "item_price"
        case quantity, checked, category, note, promoLabel = "promo_label"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        itemCode = c.lossyString(.itemCode) ?? ""
        itemName = c.lossyString(.itemName) ?? ""
        itemPrice = c.lossyDouble(.itemPrice) ?? 0
        quantity = max(1, c.lossyInt(.quantity) ?? 1)
        checked = c.lossyBool(.checked) ?? false
        category = c.lossyString(.category)
        note = c.lossyString(.note)
        promoLabel = c.lossyString(.promoLabel)
    }

    init(_ candidate: CartCandidate) {
        itemCode = candidate.itemCode; itemName = candidate.itemName; itemPrice = candidate.itemPrice
        quantity = 1; checked = false; category = candidate.category; note = nil; promoLabel = nil
    }
}

struct Household: Decodable, Hashable {
    let householdId: String
    let householdName: String
    let inviteCode: String
    let role: String
    let memberCount: Int
}

struct CategoryOption: Decodable, Hashable, Identifiable {
    let name: String
    let total: Int
    var id: String { name }
}

struct SessionUser: Decodable, Hashable {
    let name: String?
    let email: String?
    let image: String?
}

struct RecipeMatch: Decodable, Identifiable {
    let ingredient: String
    let product: Product?
    let alternatives: [Product]
    var id: String { ingredient }

    enum CodingKeys: String, CodingKey { case ingredient, product, alternatives }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ingredient = c.lossyString(.ingredient) ?? ""
        product = try? c.decodeIfPresent(Product.self, forKey: .product)
        alternatives = c.lossyArray(Product.self, .alternatives)
    }
}

// MARK: - API responses

struct ProductsResponse: Decodable {
    let products: [Product]
    let total: Int
    let page: Int
    let pages: Int
    /// Newest price scan for the branch, ISO 8601. Sent with page 1 only.
    let lastUpdated: String?

    var lastUpdatedDate: Date? {
        guard let lastUpdated else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: lastUpdated) ?? ISO8601DateFormatter().date(from: lastUpdated)
    }
}

struct PromosResponse: Decodable {
    let promos: [Promo]
    let total: Int
    let page: Int
    let pages: Int
}

struct CategoriesResponse: Decodable { let categories: [CategoryOption] }
struct FavouritesResponse: Decodable { let favourites: [String] }
struct ShoppingListResponse: Decodable { let items: [CartItem] }
struct HouseholdResponse: Decodable { let household: Household?; let error: String? }
struct ErrorResponse: Decodable { let error: String? }
struct AuthSessionResponse: Decodable { let user: SessionUser? }

struct RecipeResponse: Decodable {
    let results: [RecipeMatch]?
    let recipe: String?
    let error: String?
}

/// Navigation value for "open this product by barcode".
struct ProductRef: Hashable {
    let code: String
}
