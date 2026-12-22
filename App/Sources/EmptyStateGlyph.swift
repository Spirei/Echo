import SwiftUI

/// The app's empty states share a soft, understated symbol tile at the same optical size. Use the
/// current accent only for the surface so every category remains readable on the chosen page palette.
struct EmptyStateGlyph: View {
    let symbol: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.reduceTransparency) private var reduceTransparency
    @AppStorage(Pref.pagePalette) private var palette = PagePalette.original
    private var accent = ButtonAccentPreference()

    init(_ symbol: String) { self.symbol = symbol }

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        let tint = accent.colors.tint(in: scheme)
        ZStack {
            if reduceTransparency {
                shape.fill(palette.surfaces(in: scheme).card)
            } else {
                shape.fill(LinearGradient(colors: [tint.opacity(dark ? 0.12 : 0.09), Color.primary.opacity(0.025)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            shape.strokeBorder(Color.primary.opacity(dark ? 0.10 : 0.085), lineWidth: 0.75)
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Color.primary.opacity(dark ? 0.64 : 0.63))
                .frame(width: 41, height: 41)
        }
        .frame(width: 56, height: 56)
        .accessibilityHidden(true)
    }
}

/// Fits in ContentUnavailableView while keeping its title and the existing descriptive text and actions.
struct EmptyStateLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    init(_ title: LocalizedStringKey, symbol: String) {
        self.title = title
        self.symbol = symbol
    }

    var body: some View {
        VStack(spacing: 11) {
            EmptyStateGlyph(symbol)
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}
