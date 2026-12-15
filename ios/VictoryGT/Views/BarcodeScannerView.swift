import SwiftUI
import UIKit
import VisionKit

/// Scans a product barcode with the camera (VisionKit), with manual entry as a fallback.
struct BarcodeScannerSheet: View {
    let onCode: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var manualCode = ""
    @State private var scannerReady = false

    private var scannerSupported: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if scannerSupported {
                    BarcodeScanner(isActive: scannerReady, onCode: submit)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(alignment: .bottom) {
                            Text("כוון את המצלמה לברקוד של המוצר")
                                .font(.footnote.bold())
                                .padding(8)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding()
                        }
                } else {
                    ContentUnavailableView(
                        "הסורק לא זמין",
                        systemImage: "camera",
                        description: Text("אפשר לאשר גישה למצלמה בהגדרות, או להקליד את הברקוד.")
                    )
                }

                HStack {
                    TextField("הקלדת ברקוד", text: $manualCode)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                        .environment(\.layoutDirection, .leftToRight)
                    Button("חיפוש") { submit(manualCode) }
                        .buttonStyle(.borderedProminent)
                        .disabled(manualCode.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding()
            .navigationTitle("סריקת ברקוד")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ביטול") { dismiss() }
                }
            }
            .task {
                // Start the camera once the sheet is on screen.
                try? await Task.sleep(for: .milliseconds(300))
                scannerReady = true
            }
        }
    }

    private func submit(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onCode(trimmed)
    }
}

private struct BarcodeScanner: UIViewControllerRepresentable {
    let isActive: Bool
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onCode = onCode
        if isActive && !scanner.isScanning {
            try? scanner.startScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void
        private var delivered = false

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            deliver(from: addedItems, scanner: dataScanner)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            deliver(from: [item], scanner: dataScanner)
        }

        private func deliver(from items: [RecognizedItem], scanner: DataScannerViewController) {
            guard !delivered else { return }
            for item in items {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue, !payload.isEmpty {
                    delivered = true
                    scanner.stopScanning()
                    onCode(payload)
                    return
                }
            }
        }
    }
}

// MARK: - Scan button on every screen

private struct OpenScannerKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// Opens the barcode scanner of the surrounding tab. Nil where no scanner host is set up.
    var openScanner: (() -> Void)? {
        get { self[OpenScannerKey.self] }
        set { self[OpenScannerKey.self] = newValue }
    }
}

/// Owns the scanner sheet for one NavigationStack and pushes the scanned product onto its path.
private struct ScannerHost: ViewModifier {
    @Binding var path: NavigationPath
    @Environment(AppModel.self) private var model
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .environment(\.openScanner, { isPresented = true })
            .sheet(isPresented: $isPresented) {
                BarcodeScannerSheet { code in
                    isPresented = false
                    path.append(ProductRef(code: code))
                }
                .appEnvironment(model)
            }
    }
}

/// Barcode button for a toolbar; shows nothing outside a scanner host.
struct ScanToolbarButton: View {
    @Environment(\.openScanner) private var openScanner

    var body: some View {
        if let openScanner {
            Button {
                openScanner()
            } label: {
                Image(systemName: "barcode.viewfinder")
            }
            .accessibilityLabel("סריקת ברקוד")
        }
    }
}

extension View {
    /// Put on a NavigationStack: lets every screen in it open the scanner.
    func scannerHost(path: Binding<NavigationPath>) -> some View {
        modifier(ScannerHost(path: path))
    }

    /// Adds the barcode button to this screen's navigation bar.
    func scanButton() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ScanToolbarButton()
            }
        }
    }
}
