import SwiftUI
import UIKit

struct HouseholdView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var joinCode = ""
    @State private var joining = false
    @State private var message: String?
    @State private var joined = false

    var body: some View {
        NavigationStack {
            Form {
                if let household = model.household {
                    Section {
                        LabeledContent("קוד הזמנה") {
                            Text(household.inviteCode)
                                .font(.title3.monospaced().bold())
                                .environment(\.layoutDirection, .leftToRight)
                                .textSelection(.enabled)
                        }
                        LabeledContent("חברים", value: "\(household.memberCount)")
                        ShareLink(item: "הצטרפו לרשימת הקניות שלי באפליקציית ויקטורי עם הקוד: \(household.inviteCode)") {
                            Label("שליחת הקוד", systemImage: "square.and.arrow.up")
                        }
                        Button {
                            UIPasteboard.general.string = household.inviteCode
                        } label: {
                            Label("העתקת הקוד", systemImage: "doc.on.doc")
                        }
                    } header: {
                        Text(household.householdName)
                    } footer: {
                        Text("מי שמצטרף עם הקוד רואה ומעדכן את אותה רשימת קניות.")
                    }
                } else {
                    Section { ProgressView() }
                }

                Section {
                    TextField("קוד הזמנה", text: $joinCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                    Button {
                        Task { await join() }
                    } label: {
                        if joining { ProgressView() } else { Text("הצטרפות לרשימה") }
                    }
                    .disabled(joining || joinCode.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: {
                    Text("הצטרפות לרשימה של מישהו אחר")
                } footer: {
                    if let message {
                        Text(message).foregroundStyle(joined ? Color.priceGreen : Color.brand)
                    } else {
                        Text("המוצרים שכבר ברשימה שלך יעברו לרשימה המשותפת.")
                    }
                }
            }
            .navigationTitle("שיתוף עם בני הבית")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("סגירה") { dismiss() }
                }
            }
            .task { await model.loadHousehold() }
        }
    }

    private func join() async {
        joining = true
        defer { joining = false }
        if let error = await model.joinHousehold(code: joinCode) {
            joined = false
            message = error
        } else if model.auth.isSignedIn {
            joined = true
            message = "הצטרפת לרשימה המשותפת"
            joinCode = ""
        }
    }
}
