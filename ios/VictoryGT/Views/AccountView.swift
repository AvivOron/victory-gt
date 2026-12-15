import SwiftUI

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("חשבון") {
                    if auth.isSignedIn {
                        if let name = auth.user?.name { LabeledContent("שם", value: name) }
                        if let email = auth.user?.email {
                            LabeledContent("אימייל") {
                                Text(email).environment(\.layoutDirection, .leftToRight)
                            }
                        }
                        Button("התנתקות", role: .destructive) { model.signOut() }
                    } else {
                        Button {
                            Task { await model.signIn() }
                        } label: {
                            if auth.isSigningIn { ProgressView() } else { Label("התחברות עם Google", systemImage: "person.crop.circle.badge.plus") }
                        }
                        .disabled(auth.isSigningIn)
                    }
                }

                Section {
                    Link(destination: AppConfig.baseURL.appending(path: "prices")) {
                        Label("פתיחת האתר", systemImage: "safari")
                    }
                } footer: {
                    Text("מחירון ומבצעים של ויקטורי גני תקווה, מתוך מאגר שקיפות המחירים של רשות ההגנה לצרכן. המחירים מתעדכנים כמה פעמים ביום.")
                }

                Section {
                    LabeledContent("גרסה", value: Bundle.main.versionString)
                }
            }
            .navigationTitle("הגדרות")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("סגירה") { dismiss() }
                }
            }
        }
    }
}

private extension Bundle {
    var versionString: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
