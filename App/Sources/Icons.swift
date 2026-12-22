import AppKit
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

// Production wiring lives outside the cache so its tests never access the user's Keychain or preferences.
@MainActor
extension IconStore {
    static let shared: IconStore = {
        #if DEBUG
        // Offline compatibility checks render the palette without accessing the user's icon cache or Keychain.
        if CommandLine.arguments.contains("--selftest-compatibility") || CommandLine.arguments.contains("--snapshot") {
            return IconStore(cacheDir: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString),
                             key: SymmetricKey(size: .bits256), iconsEnabled: { false })
        }
        #endif
        return IconStore(
            cacheDir: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appending(path: "Icons", directoryHint: .isDirectory),
            key: cacheKey(),
            customDir: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appending(path: "Echo/CustomIcons", directoryHint: .isDirectory),
            iconsEnabled: { enabled }
        )
    }()

    static var enabled: Bool { UserDefaults.standard.object(forKey: Pref.showIcons) as? Bool ?? true }

    /// Preserve the existing key, encrypted files, and keyed file names across upgrades.
    private static func cacheKey() -> SymmetricKey {
        let service = "com.spire.echo.iconcache"
        if let data = Keychain.read(service: service), data.count == 32 { return SymmetricKey(data: data) }
        let key = SymmetricKey(size: .bits256)
        Keychain.write(key.withUnsafeBytes { Data($0) }, service: service)
        return key
    }
}

/// Shape of credential and website artwork throughout the vault.
enum ItemIconStyle: String, CaseIterable {
    case roundedSquare, circle

    var title: LocalizedStringKey {
        switch self {
        case .circle: "Circle"
        case .roundedSquare: "Rounded square"
        }
    }

    func shape(size: CGFloat) -> AnyShape {
        switch self {
        case .circle: AnyShape(Circle())
        case .roundedSquare: AnyShape(RoundedRectangle(cornerRadius: size * 0.29, style: .continuous))
        }
    }

    /// Composite the artwork and its backing before masking the tile. An opaque full-size icon
    /// must only be masked once, or its antialiased edge picks up the white backing behind it.
    func tile<Artwork: View>(size: CGFloat, insetMark: Bool = false, @ViewBuilder artwork: (CGFloat) -> Artwork) -> some View {
        ZStack {
            Color.white
            if insetMark {
                artwork(size * 0.76)
            } else if self == .circle {
                artwork(size)
            } else {
                let insetSize = size * 0.76
                artwork(insetSize).clipShape(shape(size: insetSize))
            }
        }
        .frame(width: size, height: size)
        .compositingGroup()
        .clipShape(shape(size: size))
    }
}

/// Uploaded artwork wins, followed by the first website's icon and the item's initial.
struct ItemIcon: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Pref.showIcons) private var showIcons = true
    @AppStorage(Pref.itemIconStyle) private var iconStyle = ItemIconStyle.roundedSquare
    let item: VaultItem
    let size: CGFloat
    var overrideData: Data? = nil
    var ignoreCustom = false

    private struct LoadID: Hashable {
        let host: String?
        let cached: Bool
        let unlocked: Bool
        let customCached: Bool
        let enabled: Bool
    }

    var body: some View {
        let store = IconStore.shared
        let customID = IconStore.customKey(account: item.accountId, itemID: item.id)
        let custom = ignoreCustom || item.id.isEmpty ? nil : store.image(for: customID)
        let bundled = showIcons ? WebsiteLogoLibrary.image(for: item.iconHost) : nil
        let load = LoadID(host: item.iconHost, cached: bundled != nil || item.iconHost.flatMap(store.image(for:)) != nil,
                          unlocked: model.isUnlocked && !model.lockClosing, customCached: custom != nil, enabled: showIcons)
        Group {
            if let image = overrideData.flatMap({ IconStore.thumbnail($0) }) ?? custom {
                iconImage(image)
            } else if let bundled {
                iconImage(bundled, insetMark: WebsiteLogoLibrary.requiresMarkInset(for: item.iconHost))
            } else if showIcons, let host = item.iconHost, let image = store.image(for: host) {
                iconImage(image)
            } else {
                Monogram(name: item.name, size: size)
            }
        }
        .animation(.easeOut(duration: 0.2), value: item.iconHost.flatMap(store.image(for:)) != nil)
        .task(id: load) {
            // A visible row can lose its image to LRU eviction or another account being locked.
            guard load.unlocked else { return }
            if !ignoreCustom, !item.id.isEmpty { store.requestCustom(customID) }
            guard load.enabled, overrideData == nil, store.image(for: customID) == nil || ignoreCustom,
                  !load.cached, let host = load.host else { return }
            store.request(host: host, environment: model.session(for: item.accountId)?.environment ?? store.fallbackEnvironment)
        }
    }

    private func iconImage(_ image: NSImage, insetMark: Bool = false) -> some View {
        iconStyle.tile(size: size, insetMark: insetMark) { artworkSize in
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: artworkSize, height: artworkSize)
        }
    }

}

/// The file is rasterized and bounded before saving; the original file never enters the vault cache.
@MainActor
enum CustomIconPicker {
    static func png(_ image: NSImage) throws -> Data {
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let data = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return data
    }

    static func choose(maxPixels: Int = 512) async throws -> Data? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .svg]
        panel.allowsMultipleSelection = false
        guard await panel.begin() == .OK, let url = panel.url else { return nil }
        let data = try Data(contentsOf: url)
        guard let image = IconStore.thumbnail(data, maxPixels: maxPixels) ?? NSImage(data: data),
              let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:]),
              let bounded = IconStore.thumbnail(png, maxPixels: maxPixels),
              let result = bounded.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let output = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return output
    }
}
