import SwiftUI
import UIKit

// MARK: - Colors

extension Color {
    /// Victory red (#e31837), same as the web app.
    static let brand = Color(red: 227 / 255, green: 24 / 255, blue: 55 / 255)
    /// Darker red for the end of the brand gradient.
    static let brandDeep = Color(red: 166 / 255, green: 10 / 255, blue: 40 / 255)
    /// Price green, brighter in dark mode so it stays readable.
    static let priceGreen = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 74 / 255, green: 222 / 255, blue: 128 / 255, alpha: 1)
            : UIColor(red: 21 / 255, green: 128 / 255, blue: 61 / 255, alpha: 1)
    })
    static let screenBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
}

enum Theme {
    static let cardRadius: CGFloat = 20
    static let imageRadius: CGFloat = 14
    static let brandGradient = LinearGradient(colors: [.brand, .brandDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let springy = Animation.spring(response: 0.32, dampingFraction: 0.72)

    /// Rounded large and inline navigation titles, to match the rounded body font.
    static func styleNavigationBars() {
        let large = UIFont.systemFont(ofSize: 34, weight: .bold)
        let inline = UIFont.systemFont(ofSize: 17, weight: .semibold)
        if let descriptor = large.fontDescriptor.withDesign(.rounded) {
            UINavigationBar.appearance().largeTitleTextAttributes = [.font: UIFont(descriptor: descriptor, size: 34)]
        }
        if let descriptor = inline.fontDescriptor.withDesign(.rounded) {
            UINavigationBar.appearance().titleTextAttributes = [.font: UIFont(descriptor: descriptor, size: 17)]
        }
    }
}

// MARK: - Cards

private struct CardModifier: ViewModifier {
    var padding: CGFloat
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.04))
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.07), radius: 10, x: 0, y: 4)
    }
}

extension View {
    /// Rounded card on the grouped background, light shadow in light mode.
    func card(padding: CGFloat = 12) -> some View {
        modifier(CardModifier(padding: padding))
    }

    /// A List row that shows its own card: no separator, no row background, roomy insets.
    func cardRow(vertical: CGFloat = 6) -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: vertical, leading: 16, bottom: vertical, trailing: 16))
    }

    /// Makes the whole row open `value` without the List's disclosure arrow next to the card.
    func navigationRow<Value: Hashable>(_ value: Value) -> some View {
        background(NavigationLink(value: value) { EmptyView() }.opacity(0))
    }

    /// Plain List on the grouped background, for screens made of cards.
    func cardList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.screenBackground)
    }

    func shimmering() -> some View {
        modifier(Shimmer())
    }
}

// MARK: - Loading placeholders

private struct Shimmer: ViewModifier {
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geometry in
                    LinearGradient(colors: [.clear, .white.opacity(0.28), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geometry.size.width * 0.5)
                        .offset(x: phase * geometry.size.width * 1.5)
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .allowsHitTesting(false)
            }
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
            }
    }
}

/// Grey card shaped like a product row, shown while the first page loads.
struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: Theme.imageRadius, style: .continuous)
                .fill(.quaternary)
                .frame(width: 78, height: 78)
            VStack(alignment: .leading, spacing: 9) {
                Capsule().fill(.quaternary).frame(height: 12)
                Capsule().fill(.quaternary).frame(width: 110, height: 10)
                Capsule().fill(.quaternary).frame(width: 64, height: 18)
            }
            Spacer(minLength: 40)
        }
        .card()
        .shimmering()
        .accessibilityHidden(true)
    }
}

/// Six placeholder cards for the first load of a list.
struct SkeletonList: View {
    var count = 6

    var body: some View {
        ForEach(0..<count, id: \.self) { _ in
            SkeletonRow().cardRow()
        }
    }
}

/// Small count line above a list, like "1,234 מוצרים".
struct ListCountHeader: View {
    let text: String
    var systemImage: String = "square.grid.2x2"

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .contentTransition(.numericText())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 0, trailing: 20))
    }
}
