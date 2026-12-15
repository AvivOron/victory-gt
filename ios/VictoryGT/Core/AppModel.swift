import Observation
import SwiftUI

/// App-wide state shared by every tab: categories, favourites, the household shopping list.
@MainActor
@Observable
final class AppModel {
    let auth: AuthManager

    var categories: [CategoryOption] = []
    var favouriteCodes: Set<String> = []
    var householdFavouriteCodes: Set<String> = []
    var cart: [CartItem] = []
    var household: Household?

    var pendingCodes: Set<String> = []
    var isLoadingCart = false

    /// Shown as an alert by RootView.
    var alertMessage: String?
    /// Set when an action needs Google sign-in; RootView offers to sign in.
    var signInPrompt = false

    init(auth: AuthManager) {
        self.auth = auth
    }

    var cartCount: Int { cart.reduce(0) { $0 + $1.quantity } }

    func quantityInCart(_ itemCode: String) -> Int {
        cart.first { $0.itemCode == itemCode }?.quantity ?? 0
    }

    // MARK: - Loading

    func loadCategories() async {
        guard categories.isEmpty else { return }
        categories = (try? await APIClient.shared.categories()) ?? []
    }

    func loadUserData() async {
        guard auth.isSignedIn else { clearUserData(); return }
        async let favouritesLoad: Void = loadFavourites()
        async let cartLoad: Void = loadCart()
        async let householdLoad: Void = loadHousehold()
        _ = await (favouritesLoad, cartLoad, householdLoad)
    }

    func clearUserData() {
        favouriteCodes = []
        householdFavouriteCodes = []
        cart = []
        household = nil
    }

    func loadFavourites() async {
        guard auth.isSignedIn else { return }
        do {
            favouriteCodes = Set(try await APIClient.shared.favourites())
        } catch {
            handle(error, silent: true)
        }
    }

    func loadHouseholdFavourites() async {
        guard auth.isSignedIn else { return }
        do {
            householdFavouriteCodes = Set(try await APIClient.shared.householdFavourites())
        } catch {
            handle(error, silent: true)
        }
    }

    func loadCart() async {
        guard auth.isSignedIn else { return }
        isLoadingCart = true
        defer { isLoadingCart = false }
        do {
            cart = try await APIClient.shared.shoppingList()
        } catch {
            handle(error, silent: true)
        }
    }

    func loadHousehold() async {
        guard auth.isSignedIn else { return }
        do {
            household = try await APIClient.shared.household()
        } catch {
            handle(error, silent: true)
        }
    }

    // MARK: - Favourites

    func toggleFavourite(_ itemCode: String) async {
        guard requireSignIn() else { return }
        let isOn = favouriteCodes.contains(itemCode)
        pendingCodes.insert(itemCode)
        defer { pendingCodes.remove(itemCode) }
        do {
            try await APIClient.shared.setFavourite(itemCode, on: !isOn)
            if isOn {
                favouriteCodes.remove(itemCode)
            } else {
                favouriteCodes.insert(itemCode)
                householdFavouriteCodes.remove(itemCode)
            }
        } catch {
            handle(error)
        }
    }

    // MARK: - Shopping list

    func addToCart(_ item: CartCandidate) async {
        guard item.isAvailable else {
            alertMessage = "המוצר אזל מהמלאי כרגע."
            return
        }
        guard requireSignIn() else { return }
        pendingCodes.insert(item.itemCode)
        defer { pendingCodes.remove(item.itemCode) }
        do {
            try await APIClient.shared.addToCart(item)
            if let index = cart.firstIndex(where: { $0.itemCode == item.itemCode }) {
                cart[index].quantity += 1
                cart[index].checked = false
            } else {
                cart.append(CartItem(item))
            }
            await loadCart()
        } catch {
            handle(error)
        }
    }

    func decrement(_ itemCode: String) async {
        guard requireSignIn() else { return }
        pendingCodes.insert(itemCode)
        defer { pendingCodes.remove(itemCode) }
        do {
            try await APIClient.shared.removeFromCart(itemCode)
            if let index = cart.firstIndex(where: { $0.itemCode == itemCode }) {
                if cart[index].quantity <= 1 {
                    cart.remove(at: index)
                } else {
                    cart[index].quantity -= 1
                }
            }
        } catch {
            handle(error)
        }
    }

    func remove(_ itemCode: String) async {
        let previous = cart
        cart.removeAll { $0.itemCode == itemCode }
        do {
            try await APIClient.shared.removeFromCart(itemCode, removeAll: true)
        } catch {
            cart = previous
            handle(error)
        }
    }

    func toggleChecked(_ item: CartItem) async {
        let next = !item.checked
        if let index = cart.firstIndex(where: { $0.itemCode == item.itemCode }) {
            cart[index].checked = next
        }
        do {
            try await APIClient.shared.setChecked(item.itemCode, checked: next)
        } catch {
            if let index = cart.firstIndex(where: { $0.itemCode == item.itemCode }) {
                cart[index].checked = item.checked
            }
            handle(error)
        }
    }

    func setNote(_ item: CartItem, note: String) async {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let index = cart.firstIndex(where: { $0.itemCode == item.itemCode }) {
            cart[index].note = trimmed.isEmpty ? nil : trimmed
        }
        do {
            try await APIClient.shared.setNote(item.itemCode, note: trimmed)
        } catch {
            handle(error)
        }
    }

    func clearCart() async {
        let items = cart
        cart = []
        await withTaskGroup(of: Void.self) { group in
            for item in items {
                group.addTask { try? await APIClient.shared.removeFromCart(item.itemCode, removeAll: true) }
            }
        }
        await loadCart()
    }

    /// Removes the items already checked off (in the basket) from the shared list.
    func clearChecked() async {
        let done = cart.filter(\.checked)
        guard !done.isEmpty else { return }
        cart.removeAll { $0.checked }
        await withTaskGroup(of: Void.self) { group in
            for item in done {
                group.addTask { try? await APIClient.shared.removeFromCart(item.itemCode, removeAll: true) }
            }
        }
        await loadCart()
    }

    // MARK: - Household

    /// Returns an error message to show, or nil on success.
    func joinHousehold(code: String) async -> String? {
        guard requireSignIn() else { return nil }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { return "צריך להזין קוד הזמנה" }
        do {
            household = try await APIClient.shared.joinHousehold(code: trimmed)
            await loadCart()
            await loadHouseholdFavourites()
            return nil
        } catch {
            if case APIError.unauthorized = error { handle(error); return nil }
            return error.localizedDescription
        }
    }

    // MARK: - Helpers

    @discardableResult
    func requireSignIn() -> Bool {
        if auth.isSignedIn { return true }
        signInPrompt = true
        return false
    }

    func signIn() async {
        do {
            try await auth.signIn()
            await loadUserData()
        } catch {
            if !AuthManager.isCancellation(error) {
                alertMessage = error.localizedDescription
            }
        }
    }

    func signOut() {
        auth.signOut()
        clearUserData()
    }

    private func handle(_ error: Error, silent: Bool = false) {
        if case APIError.unauthorized = error {
            // The saved session is no longer valid.
            signOut()
            signInPrompt = true
            return
        }
        if !silent { alertMessage = error.localizedDescription }
    }
}
