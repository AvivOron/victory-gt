import SwiftUI

enum AppConfig {
    /// The deployed web app. All API routes live under this path.
    static let baseURL = URL(string: "https://www.avivo.dev/victory-gt")!

    /// Custom URL scheme the web sign-in bridge (/api/mobile/session) redirects to.
    static let callbackScheme = "victorygt"

    static func productImageURL(_ itemCode: String) -> URL {
        baseURL.appending(path: "products/\(itemCode).jpg")
    }
}

extension Double {
    var shekel: String { String(format: "₪%.2f", self) }
}

extension String {
    /// Parses numeric strings like "12.90"; returns nil for empty or non-positive values.
    var positiveNumber: Double? {
        guard let value = Double(trimmingCharacters(in: .whitespaces)), value > 0, value.isFinite else { return nil }
        return value
    }
}
