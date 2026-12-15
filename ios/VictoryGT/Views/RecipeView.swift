import SwiftUI

/// Recipe Finder: paste a recipe link or describe a dish; the server (Gemini) finds the
/// ingredients and matches them to products in the branch.
struct RecipeView: View {
    @Environment(AppModel.self) private var model
    @Environment(AuthManager.self) private var auth
    @Environment(\.dismiss) private var dismiss

    @State private var urlText = ""
    @State private var dishText = ""
    @State private var loading = false
    @State private var error: String?
    @State private var matches: [RecipeMatch]?
    @State private var recipe: String?
    @State private var emailState: EmailState = .idle
    @State private var path = NavigationPath()

    enum EmailState { case idle, sending, sent, failed }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    TextField("קישור למתכון", text: $urlText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("או תאר מנה, למשל: שקשוקה לארבעה", text: $dishText, axis: .vertical)
                        .lineLimit(2...5)
                    Button {
                        Task { await find() }
                    } label: {
                        HStack(spacing: 8) {
                            Spacer()
                            if loading {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: "sparkles")
                                Text("מצא מוצרים").bold()
                            }
                            Spacer()
                        }
                        .foregroundStyle(.white)
                    }
                    .disabled(findDisabled)
                    .listRowBackground(Theme.brandGradient.opacity(findDisabled && !loading ? 0.45 : 1))
                    .sensoryFeedback(.success, trigger: matches?.count)
                } footer: {
                    if let error {
                        Text(error).foregroundStyle(Color.brand)
                    } else if loading {
                        Text("זה יכול לקחת כמה שניות…")
                    }
                }

                if let recipe {
                    Section("המתכון") {
                        RecipeMarkdown(markdown: recipe)
                        if auth.isSignedIn {
                            Button {
                                Task { await email(recipe) }
                            } label: {
                                switch emailState {
                                case .idle: Label("שליחת המתכון למייל שלי", systemImage: "envelope")
                                case .sending: ProgressView()
                                case .sent: Label("נשלח למייל שלך", systemImage: "checkmark")
                                case .failed: Label("השליחה נכשלה, לנסות שוב?", systemImage: "exclamationmark.triangle")
                                }
                            }
                            .disabled(emailState == .sending || emailState == .sent)
                        }
                    }
                }

                if let matches {
                    let found = matches.compactMap(\.product)
                    Section {
                        ForEach(matches) { match in
                            MatchRow(match: match)
                        }
                    } header: {
                        Text("מצרכים (\(found.count) מתוך \(matches.count) נמצאו)")
                    } footer: {
                        if !found.isEmpty {
                            Button {
                                Task {
                                    for product in found where model.quantityInCart(product.itemCode) == 0 {
                                        await model.addToCart(CartCandidate(product))
                                        if !auth.isSignedIn { break }
                                    }
                                }
                            } label: {
                                Label("הוספת כל המצרכים לרשימה", systemImage: "cart.badge.plus")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, 8)
                        }
                    }
                }
            }
            .navigationTitle("מתכונים")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("סגירה") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    ScanToolbarButton()
                }
            }
            .productDestinations()
        }
        .scannerHost(path: $path)
    }

    private var findDisabled: Bool {
        loading || (urlText.trimmingCharacters(in: .whitespaces).isEmpty && dishText.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    private func find() async {
        loading = true
        error = nil
        matches = nil
        recipe = nil
        emailState = .idle
        defer { loading = false }
        do {
            let response = try await APIClient.shared.recipe(
                url: urlText.trimmingCharacters(in: .whitespacesAndNewlines),
                text: dishText.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            if let message = response.error {
                error = message
            } else {
                matches = response.results ?? []
                recipe = response.recipe
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func email(_ recipe: String) async {
        emailState = .sending
        let title = recipe
            .split(separator: "\n")
            .first { $0.hasPrefix("# ") }
            .map { String($0.dropFirst(2)).trimmingCharacters(in: .whitespaces) } ?? "מתכון"
        do {
            try await APIClient.shared.emailRecipe(recipe, title: title)
            emailState = .sent
        } catch {
            emailState = .failed
        }
    }
}

private struct MatchRow: View {
    let match: RecipeMatch
    @State private var showAlternatives = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(match.ingredient).font(.caption.bold()).foregroundStyle(.secondary)
            if let product = match.product {
                NavigationLink(value: product) {
                    ProductRow(product: product, inCard: false)
                }
                if !match.alternatives.isEmpty {
                    DisclosureGroup("חלופות (\(match.alternatives.count))", isExpanded: $showAlternatives) {
                        ForEach(match.alternatives) { alternative in
                            NavigationLink(value: alternative) {
                                ProductRow(product: alternative, inCard: false)
                            }
                        }
                    }
                    .font(.footnote)
                }
            } else {
                Text("לא נמצא מוצר מתאים בסניף").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

/// Small renderer for the recipe Markdown the server returns (#, ##, lists, **bold**).
struct RecipeMarkdown: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(markdown.components(separatedBy: "\n").enumerated()), id: \.offset) { _, rawLine in
                line(rawLine.trimmingCharacters(in: .whitespaces))
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func line(_ line: String) -> some View {
        if line.isEmpty {
            EmptyView()
        } else if line.hasPrefix("## ") {
            Text(inline(String(line.dropFirst(3)))).font(.headline).padding(.top, 6)
        } else if line.hasPrefix("# ") {
            Text(inline(String(line.dropFirst(2)))).font(.title3.bold())
        } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•")
                Text(inline(String(line.dropFirst(2))))
            }
        } else {
            Text(inline(line))
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
