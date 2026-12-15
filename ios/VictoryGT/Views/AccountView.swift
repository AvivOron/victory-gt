import SwiftUI

struct AccountView: View {
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Text(initials)
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(width: 58, height: 58)
                            .background(Theme.brandGradient, in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(auth.user?.name ?? (auth.isSignedIn ? "מחובר" : "אורח"))
                                .font(.headline)
                            Text(auth.isSignedIn ? "המועדפים והרשימה מסונכרנים עם האתר" : "התחבר כדי לשמור מועדפים ורשימת קניות")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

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

private extension AccountView {
    var initials: String {
        guard let name = auth.user?.name, let first = name.split(separator: " ").first?.first else { return "V" }
        return String(first)
    }
}

private extension Bundle {
    var versionString: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
