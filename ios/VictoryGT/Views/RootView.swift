import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth

    var body: some View {
        @Bindable var model = model

        TabView {
            PricesView()
                .tabItem { Label("מחירון", systemImage: "basket.fill") }
            PromosView()
                .tabItem { Label("מבצעים", systemImage: "tag.fill") }
            FavouritesView()
                .tabItem { Label("מועדפים", systemImage: "heart.fill") }
            ShoppingListView()
                .tabItem { Label("רשימת קניות", systemImage: "cart.fill") }
                .badge(model.cartCount)
        }
        .task {
            await auth.refresh()
        }
        .task(id: auth.isSignedIn) {
            if auth.isSignedIn {
                await model.loadUserData()
            } else {
                model.clearUserData()
            }
        }
        .alert("צריך להתחבר", isPresented: $model.signInPrompt) {
            Button("התחברות עם Google") { Task { await model.signIn() } }
            Button("לא עכשיו", role: .cancel) {}
        } message: {
            Text("מועדפים ורשימת קניות שמורים בחשבון Google שלך, ומשותפים עם האתר.")
        }
        .alert(
            "שגיאה",
            isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })
        ) {
            Button("אישור", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
    }
}
