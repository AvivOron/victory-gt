import SwiftUI
import UIKit

@main
struct VictoryGTApp: App {
    @State private var model: AppModel

    init() {
        // Product images are static files cached for 7 days by the server; give them room on disk.
        URLCache.shared = URLCache(memoryCapacity: 50 * 1024 * 1024, diskCapacity: 300 * 1024 * 1024)
        // The app is Hebrew-only: lay out UIKit-backed bars right-to-left even on an English iPhone.
        UIView.appearance().semanticContentAttribute = .forceRightToLeft
        Theme.styleNavigationBars()
        _model = State(initialValue: AppModel(auth: AuthManager()))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .appEnvironment(model)
        }
    }
}

extension View {
    /// Shared objects, Hebrew right-to-left layout and the brand tint. Applied at the root and on sheets.
    @MainActor
    func appEnvironment(_ model: AppModel) -> some View {
        self
            .environment(model)
            .environment(model.auth)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "he_IL"))
            .tint(.brand)
            .fontDesign(.rounded)
    }
}
