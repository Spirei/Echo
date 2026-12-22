import SwiftUI

/// A page palette is independent of the preferred appearance. Every option supplies light and dark surfaces.
enum PagePalette: String, CaseIterable {
    case original, graphite, slate, forest, sand, gradient

    var title: LocalizedStringKey {
        switch self {
        case .original: "Default"
        case .graphite: "Graphite"
        case .slate: "Slate"
        case .forest: "Forest"
        case .sand: "Sand"
        case .gradient: "Gradient"
        }
    }

    struct Surfaces {
        let sidebar: Color
        let canvas: Color
        let card: Color
        let edge: Color

        init(_ sidebar: UInt32, _ canvas: UInt32, _ card: UInt32, _ edge: UInt32) {
            self.sidebar = Self.color(sidebar)
            self.canvas = Self.color(canvas)
            self.card = Self.color(card)
            self.edge = Self.color(edge)
        }

        fileprivate static func color(_ rgb: UInt32) -> Color {
            Color(red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
        }
    }

    var usesCustomSurfaces: Bool { self != .original }

    func surfaces(in scheme: ColorScheme) -> Surfaces {
        switch (self, scheme) {
        case (.original, .light): Surfaces(0xECECF4, 0xF2F2F8, 0xFFFFFF, 0xE0E0E8)
        case (.original, _): Surfaces(0x20212B, 0x252630, 0x333540, 0x444651)
        case (.graphite, .light): Surfaces(0xEAEBED, 0xF5F5F6, 0xFFFFFF, 0xD8D9DB)
        case (.graphite, _): Surfaces(0x1C1E20, 0x1E1F21, 0x2B2C2E, 0x414244)
        case (.slate, .light): Surfaces(0xDFE7EF, 0xF1F5F9, 0xFBFDFF, 0xD3DFE9)
        case (.slate, _): Surfaces(0x1B242D, 0x202A34, 0x2A3744, 0x3D4956)
        case (.forest, .light): Surfaces(0xE3EAE5, 0xF1F5F1, 0xFBFDFB, 0xD6E1D8)
        case (.forest, _): Surfaces(0x1B2421, 0x202B26, 0x2B3932, 0x3D4C43)
        case (.sand, .light): Surfaces(0xEEE7DF, 0xF8F4EE, 0xFFFDF8, 0xE2D9CE)
        case (.sand, _): Surfaces(0x272320, 0x2B2723, 0x37312C, 0x49413B)
        case (.gradient, .light): Surfaces(0xE3EFF4, 0xEEF2F8, 0xFAFBFE, 0xDADFEB)
        case (.gradient, _): Surfaces(0x243248, 0x242B3C, 0x303849, 0x475061)
        }
    }

    func canvasGradient(in scheme: ColorScheme) -> LinearGradient {
        let colors: [UInt32] = scheme == .dark
            ? [0x191E32, 0x243347, 0x33263D]
            : [0xE7ECFC, 0xE7F3F6, 0xF7EAF2]
        return LinearGradient(colors: colors.map(Surfaces.color), startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    func sidebarGradient(in scheme: ColorScheme) -> LinearGradient {
        let colors: [UInt32] = scheme == .dark ? [0x1A2032, 0x243248] : [0xE4E6F4, 0xE3EFF4]
        return LinearGradient(colors: colors.map(Surfaces.color), startPoint: .top, endPoint: .bottom)
    }

    func panel(in scheme: ColorScheme) -> Color {
        usesCustomSurfaces ? surfaces(in: scheme).card : .panelStrong
    }

    func border(in scheme: ColorScheme) -> Color {
        usesCustomSurfaces ? surfaces(in: scheme).edge : .panelEdge
    }
}
