import AppKit
import SwiftUI

/// App artwork is shipped with Echo. Selecting a style changes only Echo's running Dock icon and in-app previews.
@MainActor @Observable
final class ApplicationArtwork {
    enum Style: String, CaseIterable {
        case echo, fingerprint

        var title: LocalizedStringKey {
            switch self {
            case .echo: "Echo"
            case .fingerprint: "Fingerprint"
            }
        }

        var image: NSImage {
            switch self {
            case .echo: return BrandIcon.image
            case .fingerprint:
                guard let url = Bundle.main.url(forResource: "AppIcon-Fingerprint", withExtension: "png"),
                      let image = NSImage(contentsOf: url) else { return BrandIcon.image }
                return image
            }
        }
    }

    static let shared = ApplicationArtwork()
    private(set) var style: Style = .echo
    var image: NSImage { style.image }

    func restore() {
        style = Style(rawValue: UserDefaults.standard.string(forKey: Pref.appIconStyle) ?? "") ?? .echo
        apply(style)
    }

    func apply(_ style: Style) {
        self.style = style
        UserDefaults.standard.set(style.rawValue, forKey: Pref.appIconStyle)
        NSApp.applicationIconImage = style == .echo ? nil : style.image
    }
}

/// The picker contains only Echo's built-in artwork.
struct ApplicationArtworkPicker: View {
    private let artwork = ApplicationArtwork.shared

    var body: some View {
        LabeledContent("App icon") {
            HStack(spacing: 10) {
                ForEach(ApplicationArtwork.Style.allCases, id: \.self) { style in
                    Button { artwork.apply(style) } label: {
                        VStack(spacing: 4) {
                            Image(nsImage: style.image)
                                .resizable().interpolation(.high)
                                .scaledToFit().frame(width: 40, height: 40)
                                .padding(4)
                                .background(Color.primary.opacity(artwork.style == style ? 0.08 : 0), in: .rect(cornerRadius: 13))
                                .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(
                                    artwork.style == style ? Color.brand : Color.clear, lineWidth: 1.5))
                            Text(style.title).font(.system(size: 10, weight: artwork.style == style ? .medium : .regular))
                                .foregroundStyle(artwork.style == style ? .primary : .secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(style.title))
                    .accessibilityAddTraits(artwork.style == style ? .isSelected : [])
                }
            }
        }
    }
}
