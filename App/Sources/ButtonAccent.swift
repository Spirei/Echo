import AppKit
import SwiftUI

/// Accent choices are independent of page surfaces.
enum ButtonAccent: String, CaseIterable {
    case echo, blue, green, yellow, rose, orange, violet, white, teal, graphite, custom

    static let defaultCustomHex = "3379B9"

    var title: LocalizedStringKey {
        switch self {
        case .echo: "Default"
        case .blue: "Blue"
        case .green: "Green"
        case .yellow: "Yellow"
        case .rose: "Pink"
        case .orange: "Orange"
        case .violet: "Purple"
        case .white: "White"
        case .teal: "Teal"
        case .graphite: "Graphite"
        case .custom: "Custom"
        }
    }

    struct Colors {
        let fill: Color
        let ink: Color
        let brightFill: Color
        let brightInk: Color
        let needsOutline: Bool

        init(fill rgb: UInt32, bright: UInt32) {
            fill = Self.color(rgb)
            ink = Self.contrastingInk(rgb)
            brightFill = Self.color(bright)
            brightInk = Self.contrastingInk(bright)
            needsOutline = Self.luminance(rgb) > 0.8
        }

        func tint(in scheme: ColorScheme) -> Color {
            scheme == .dark ? brightFill : fill
        }

        private static func color(_ rgb: UInt32) -> Color {
            Color(red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
        }

        private static func luminance(_ rgb: UInt32) -> Double {
            let values = [16, 8, 0].map { shift in
                let value = Double((rgb >> shift) & 255) / 255
                return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * values[0] + 0.7152 * values[1] + 0.0722 * values[2]
        }

        private static func contrastingInk(_ rgb: UInt32) -> Color {
            1.05 / (luminance(rgb) + 0.05) >= 4.5 ? .white : .black
        }
    }

    func colors(customHex: String) -> Colors {
        switch self {
        case .echo: return Colors(fill: 0x0F74B3, bright: 0x80C5EF)
        case .blue: return Colors(fill: 0x326CC4, bright: 0xA3C6FF)
        case .green: return Colors(fill: 0x4A9E54, bright: 0xA5DDAE)
        case .yellow: return Colors(fill: 0xE1AB3C, bright: 0xFFE1A0)
        case .rose: return Colors(fill: 0xE873AD, bright: 0xFBB9D6)
        case .orange: return Colors(fill: 0xDE642E, bright: 0xFFC1A0)
        case .violet: return Colors(fill: 0x7950C7, bright: 0xC6B4F5)
        case .white: return Colors(fill: 0xFFFFFF, bright: 0xFFFFFF)
        case .teal: return Colors(fill: 0x14756B, bright: 0x81D9CB)
        case .graphite: return Colors(fill: 0x59616B, bright: 0xCED3DB)
        case .custom:
            let rgb = UInt32(customHex, radix: 16).map { $0 & 0xFFFFFF } ?? 0x3379B9
            return Colors(fill: rgb, bright: rgb)
        }
    }
}

/// The preference is observed by every button style, including already-open windows and popovers.
struct ButtonAccentPreference: DynamicProperty {
    @AppStorage(Pref.buttonAccent) private var selection = ButtonAccent.echo
    @AppStorage(Pref.customButtonAccent) private var customHex = ButtonAccent.defaultCustomHex
    var colors: ButtonAccent.Colors { selection.colors(customHex: customHex) }
}

struct ButtonAccentPicker: View {
    @Binding var selection: ButtonAccent
    @Binding var customHex: String
    @State private var showing = false

    var body: some View {
        HStack(spacing: 10) {
            Button { showing.toggle() } label: {
                HStack(spacing: 9) {
                    swatch(selection)
                    Text(selection.title)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(Color.primary.opacity(0.07), in: .capsule)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Button accent color"))
            .accessibilityValue(Text(selection.title))
            .popover(isPresented: $showing, arrowEdge: .bottom) {
                VStack(spacing: 2) {
                    ForEach(ButtonAccent.allCases, id: \.self) { accent in
                        Button {
                            selection = accent
                            showing = false
                        } label: {
                            HStack(spacing: 10) {
                                swatch(accent)
                                Text(accent.title).font(.system(size: 13))
                                Spacer()
                                if accent == selection {
                                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                                }
                            }
                            .padding(.horizontal, 9)
                            .frame(height: 27)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.hover(cornerRadius: 6))
                        .accessibilityAddTraits(accent == selection ? .isSelected : [])
                    }
                }
                .padding(7)
                .frame(width: 190)
            }
            if selection == .custom {
                ColorPicker("Custom accent color", selection: customColor, supportsOpacity: false)
                    .labelsHidden()
                    .help(Text("Custom accent color"))
            }
        }
        .fixedSize()
    }

    private func swatch(_ accent: ButtonAccent) -> some View {
        Circle()
            .fill(accent.colors(customHex: customHex).fill)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.13), lineWidth: 1))
            .frame(width: 17, height: 17)
            .accessibilityHidden(true)
    }

    private var customColor: Binding<Color> {
        Binding(
            get: { ButtonAccent.custom.colors(customHex: customHex).fill },
            set: { color in
                guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return }
                let red = Int((min(max(rgb.redComponent, 0), 1) * 255).rounded())
                let green = Int((min(max(rgb.greenComponent, 0), 1) * 255).rounded())
                let blue = Int((min(max(rgb.blueComponent, 0), 1) * 255).rounded())
                customHex = String(format: "%02X%02X%02X", red, green, blue)
            }
        )
    }
}
