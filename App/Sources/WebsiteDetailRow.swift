import AppKit
import SwiftUI
import VaultwardenAPI

/// Distinguish automatic-fill app identifiers from web addresses without changing stored URIs.
enum LoginLinkKind {
    case website, android, iOS, application, ssh

    init(_ address: String) {
        let scheme = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines))?.scheme?.lowercased()
        switch scheme {
        case "androidapp", "android": self = .android
        case "iosapp", "ios", "itms-apps": self = .iOS
        case "app": self = .application
        case "ssh": self = .ssh
        default: self = .website
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .website: "Website"
        case .android: "Android app"
        case .iOS: "iOS app"
        case .application: "Application"
        case .ssh: "SSH"
        }
    }

    var symbol: String {
        switch self {
        case .website: "globe"
        case .android: "app"
        case .iOS: "iphone"
        case .application: "app"
        case .ssh: "terminal"
        }
    }
}

struct WebsiteDetailRow: View {
    let address: String
    let index: Int
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var match: URIMatch?
    @State private var openHovered = false
    @State private var copyHovered = false
    @State private var armed: Int?
    @State private var copied = false

    private var url: URL? {
        VaultItem.link(address)
    }

    private var kind: LoginLinkKind { LoginLinkKind(address) }

    private var label: LocalizedStringKey {
        if case .website = kind, index > 0 { return "Website \(index + 1)" }
        return kind.title
    }

    private var copyLabel: String {
        switch kind {
        case .website: index == 0 ? String(localized: "Website") : String(localized: "Website \(index + 1)")
        case .android: String(localized: "Android app")
        case .iOS: String(localized: "iOS app")
        case .application: String(localized: "Application")
        case .ssh: "SSH"
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Button {
                armed = model.copyCount
                model.copy(address, label: copyLabel)
            } label: {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 7) {
                        Label(label, systemImage: kind.symbol)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        addressText
                            .font(.system(size: 13))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minHeight: 32, alignment: .center)
                        if case .website = kind, let match, match != .domain {
                            Text(URIMatch.explanation(match)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(copyHovered || copied ? Color.primary : .secondary)
                        .frame(width: 32, height: 32)
                        .background(Color.primary.opacity(copyHovered ? 0.06 : 0), in: .rect(cornerRadius: 8))
                }
                .padding(.leading, 16).padding(.trailing, 8)
                .padding(.vertical, 13)
                .contentShape(.rect)
            }
            .buttonStyle(RowPressHighlight(cornerRadius: 10, inset: 4))
            .onHover { copyHovered = $0 }
            .accessibilityLabel(Text("Copy \(copyLabel)"))
            .accessibilityValue(copied ? Text("Copied") : Text(""))
            .help(copied ? Text("Copied") : Text("Copy \(copyLabel)"))
            .disabled(address.isEmpty)
            .copyTick(armed: $armed, copied: $copied)
            .onChange(of: address) { armed = nil; copied = false }
            if url != nil { openButton }
        }
    }

    private var addressText: Text {
        guard let separator = address.range(of: "://") else { return Text(verbatim: address) }
        let prefix = String(address[..<separator.upperBound])
        let remainder = String(address[separator.upperBound...])
        let tint: Color
        switch prefix.lowercased() {
        case "https://":
            tint = .adaptive(light: Color(red: 0.07, green: 0.47, blue: 0.27),
                             dark: Color(red: 0.38, green: 0.84, blue: 0.53))
        case "androidapp://", "android://":
            tint = ButtonAccent.violet.colors(customHex: ButtonAccent.defaultCustomHex).tint(in: scheme)
        case "iosapp://", "ios://", "itms-apps://":
            tint = .adaptive(light: Color(red: 0.12, green: 0.39, blue: 0.72),
                             dark: Color(red: 0.47, green: 0.74, blue: 1))
        default:
            return Text(verbatim: address)
        }
        return Text("\(Text(verbatim: prefix).foregroundColor(tint))\(Text(verbatim: remainder))")
    }

    private var openButton: some View {
        Button {
            if let url { NSWorkspace.shared.open(url) }
        } label: {
            Label("Open", systemImage: kind == .ssh ? "terminal" : "arrow.up.right")
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 32, height: 32)
                .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .foregroundStyle(openHovered ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        .background(Color.primary.opacity(openHovered ? 0.06 : 0), in: .rect(cornerRadius: 8))
        .onHover { openHovered = $0 }
        .disabled(url == nil)
        .accessibilityLabel(Text(kind == .ssh ? "Connect with SSH" : "Open website"))
        .help(Text(kind == .ssh ? "Connect with SSH" : "Open in your browser"))
        .padding(.trailing, 16)
        .padding(.vertical, 13)
    }
}
