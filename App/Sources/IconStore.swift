import AppKit
import CryptoKit
import ImageIO
import Observation
import VaultwardenAPI

/// Website icons, fetched from the account's own icon service (Vaultwarden `/icons/…`, or Bitwarden's for
/// official accounts) so domains only go to the provider you already use. The disk cache is encrypted and
/// its file names are keyed hashes, so it doesn't reveal which sites you use.
@MainActor @Observable
final class IconStore {
    /// Decoded bitmap bytes owned by this store; object/allocator overhead is not included.
    let memoryBudget: Int
    @ObservationIgnored private(set) var memoryCost = 0
    /// Decoded icons by host. Not observed as a whole: a view showing one site's icon watches only that site's slot,
    /// so an icon arriving or being evicted redraws the rows showing that site, not every icon on screen.
    @ObservationIgnored private(set) var images: [String: NSImage] = [:]
    /// One observable slot per host a view has asked about.
    @Observable final class Slot {
        fileprivate(set) var image: NSImage?
        init(image: NSImage?) { self.image = image }
    }
    @ObservationIgnored private var slots: [String: Slot] = [:]
    @ObservationIgnored private var costs: [String: Int] = [:]
    @ObservationIgnored private var access: [String: UInt64] = [:]
    @ObservationIgnored private var clock: UInt64 = 0
    @ObservationIgnored private var generation: UInt64 = 0
    private struct Request {
        let id: UUID
        let task: Task<Void, Never>
    }
    @ObservationIgnored private var inflight: [String: Request] = [:]
    @ObservationIgnored private var missing: Set<String> = []
    /// Per icon server: hash of its generic "no icon" placeholder, so we show our own initial instead.
    @ObservationIgnored private var placeholders: [String: Task<Data?, Never>] = [:]
    @ObservationIgnored var makeSession: () -> URLSession = { .shared }

    private let cacheDir: URL?
    private let customDir: URL?
    private let key: SymmetricKey
    private let iconsEnabled: @MainActor () -> Bool
    private let fetch: @MainActor (URL, URLSession) async throws -> (Data, URLResponse)

    /// Diagnostics use bundled artwork and session-only custom thumbnails. No persistent key or network.
    static func diagnostic() -> IconStore {
        IconStore(cacheDir: nil, key: SymmetricKey(size: .bits256), iconsEnabled: { false })
    }

    /// Six MiB holds about 96 of the largest 128 px icons—well beyond one visible screen. Older icons can be
    /// reconstructed from the encrypted disk cache without another network request.
    init(memoryBudget: Int = 6 * 1024 * 1024, cacheDir: URL?, key: SymmetricKey,
         customDir: URL? = nil, iconsEnabled: @escaping @MainActor () -> Bool,
         fetch: @escaping @MainActor (URL, URLSession) async throws -> (Data, URLResponse) = { url, session in
             try await session.data(from: url)
         }) {
        self.memoryBudget = max(0, memoryBudget)
        self.cacheDir = cacheDir
        self.customDir = customDir
        self.key = key
        self.iconsEnabled = iconsEnabled
        self.fetch = fetch
        if let cacheDir { try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true) }
    }

    /// The host's icon, if decoded. A view reading this redraws only when this host's icon changes.
    func image(for host: String) -> NSImage? {
        guard let image = slot(host).image else { return nil }
        touch(host)
        return image
    }

    private func slot(_ host: String) -> Slot {
        if let slot = slots[host] { return slot }
        let slot = Slot(image: images[host])
        slots[host] = slot
        return slot
    }

    private func touch(_ host: String) {
        clock &+= 1
        access[host] = clock
    }

    private func insert(_ image: NSImage, for host: String) {
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let cost = bitmap.bytesPerRow * bitmap.height
        guard cost > 0, cost <= memoryBudget else { return }
        while memoryCost + cost > memoryBudget, let oldest = access.min(by: { $0.value < $1.value })?.key {
            memoryCost -= costs.removeValue(forKey: oldest) ?? 0
            access.removeValue(forKey: oldest)
            set(nil, for: oldest)
        }
        memoryCost -= costs[host] ?? 0
        costs[host] = cost
        memoryCost += cost
        touch(host)
        set(image, for: host)
    }

    /// Changes one host's icon and tells only the views showing that host.
    private func set(_ image: NSImage?, for host: String) {
        images[host] = image
        if let slot = slots[host], slot.image !== image { slot.image = image }
    }

    /// A memory miss refills from encrypted disk before trying the icon service.
    func request(host: String, environment: ServerEnvironment?) {
        guard iconsEnabled(), image(for: host) == nil, inflight[host] == nil, !missing.contains(host) else { return }
        if let cached = readCache(host) { insert(cached, for: host); return }
        guard let source = Self.url(for: host, environment: environment) else { return }
        let session = makeSession()
        let placeholder = placeholderHash(for: environment, session: session)
        let epoch = generation, id = UUID()
        let task = Task {
            defer {
                // A late completion must not remove a newer request for the same host.
                if inflight[host]?.id == id { inflight.removeValue(forKey: host) }
            }
            let result = try? await fetch(source, session)
            guard !Task.isCancelled, generation == epoch, inflight[host]?.id == id, iconsEnabled() else { return }
            let placeholderData = await placeholder.value
            guard !Task.isCancelled, generation == epoch, inflight[host]?.id == id, iconsEnabled() else { return }
            guard let (data, response) = result,
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let image = Self.websiteThumbnail(data),
                  placeholderData != Data(SHA256.hash(data: data)) else {
                missing.insert(host)
                return
            }
            // No suspension between validation and either cache write.
            insert(image, for: host)
            writeCache(host, data)
        }
        inflight[host] = Request(id: id, task: task)
    }

    private func placeholderHash(for environment: ServerEnvironment?, session: URLSession) -> Task<Data?, Never> {
        guard let probe = Self.url(for: "echo-no-icon.invalid", environment: environment) else { return Task { nil } }
        let key = probe.host() ?? ""
        if let task = placeholders[key] { return task }
        let task = Task<Data?, Never> {
            guard let (data, _) = try? await fetch(probe, session) else { return nil }
            return Data(SHA256.hash(data: data))
        }
        placeholders[key] = task
        return task
    }

    /// Custom icons are local to this Mac and scoped to the account and item, independently of the website cache.
    static func customKey(account: String, itemID: String) -> String {
        "custom:\(account):\(itemID)"
    }

    func hasCustomIcon(for id: String) -> Bool {
        image(for: id) != nil || customData(for: id) != nil
    }

    func customData(for id: String) -> Data? {
        guard let url = customFileURL(id),
              let sealed = try? Data(contentsOf: url),
              let box = try? AES.GCM.SealedBox(combined: sealed) else { return nil }
        return try? AES.GCM.open(box, using: key)
    }

    func requestCustom(_ id: String) {
        guard image(for: id) == nil, !missing.contains(id) else { return }
        guard let data = customData(for: id), let image = Self.thumbnail(data) else {
            missing.insert(id)
            return
        }
        insert(image, for: id)
    }

    func setCustom(_ data: Data?, for id: String) throws {
        let url = customFileURL(id)
        // A disk-backed store must confirm the save before changing what the user sees.
        // A diagnostic store has neither directory and forgets the thumbnail on lock.
        guard url != nil || (cacheDir == nil && customDir == nil) else { throw CocoaError(.fileWriteUnknown) }
        if let data {
            guard let image = Self.thumbnail(data) else { throw CocoaError(.fileWriteUnknown) }
            if let url {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                guard let sealed = try AES.GCM.seal(data, using: key).combined else { throw CocoaError(.fileWriteUnknown) }
                try sealed.write(to: url, options: .atomic)
            }
            removeImage(id)
            missing.remove(id)
            insert(image, for: id)
        } else {
            if let url, FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            removeImage(id)
            missing.insert(id)
        }
    }

    private func customFileURL(_ id: String) -> URL? {
        guard let customDir else { return nil }
        let parts = id.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        let accountDirectory = fileName("account-icons:" + parts[1])
        return customDir.appending(path: accountDirectory).appending(path: fileName(id))
    }

    func forgetCustomIcons(account: String) {
        let directory = customDir?.appending(path: fileName("account-icons:" + account))
        if let directory { try? FileManager.default.removeItem(at: directory) }
        for id in Array(images.keys) where id.hasPrefix("custom:" + account + ":") || id == "account-avatar:" + account {
            removeImage(id)
        }
    }

    private func removeImage(_ id: String) {
        memoryCost -= costs.removeValue(forKey: id) ?? 0
        access.removeValue(forKey: id)
        set(nil, for: id)
    }

    /// Refetch from the user's configured icon server and discard the cached response.
    func refresh(host: String, environment: ServerEnvironment?) {
        inflight.removeValue(forKey: host)?.task.cancel()
        missing.remove(host)
        removeImage(host)
        if let file = fileURL(host) { try? FileManager.default.removeItem(at: file) }
        if iconsEnabled(), let url = Self.url(for: host, environment: environment) {
            URLCache.shared.removeCachedResponse(for: URLRequest(url: url))
        }
        request(host: host, environment: environment)
    }

    /// Releases decoded icons and invalidates all pending writes, retaining encrypted disk entries.
    func clearMemory() {
        generation &+= 1
        inflight.values.forEach { $0.task.cancel() }
        inflight = [:]
        placeholders.values.forEach { $0.cancel() }
        placeholders = [:]
        images = [:]
        for slot in slots.values where slot.image != nil { slot.image = nil }
        costs = [:]
        access = [:]
        memoryCost = 0
        clock = 0
        missing = []
    }

    /// Explicitly forget both tiers, e.g. when icons are turned off in Settings.
    func clear() {
        clearMemory()
        guard let cacheDir else { return }
        try? FileManager.default.removeItem(at: cacheDir)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    static func url(for host: String, environment: ServerEnvironment?) -> URL? {
        let safe = host.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
        guard !safe.isEmpty, let root = environment?.iconsURL else { return nil }
        return root.appending(path: "\(safe)/icon.png")
    }

    private func fileName(_ host: String) -> String {
        HMAC<SHA256>.authenticationCode(for: Data(host.utf8), using: key).map { String(format: "%02x", $0) }.joined()
    }

    private func fileURL(_ host: String) -> URL? {
        cacheDir?.appending(path: fileName(host))
    }

    private func readCache(_ host: String) -> NSImage? {
        guard let file = fileURL(host), let sealed = try? Data(contentsOf: file),
              let box = try? AES.GCM.SealedBox(combined: sealed),
              let data = try? AES.GCM.open(box, using: key) else { return nil }
        return Self.websiteThumbnail(data)
    }

    /// Do not enlarge a 16 or 32 pixel website favicon into a Retina-sized credential icon.
    /// Custom user-selected artwork continues to use the general thumbnail decoder.
    static func websiteThumbnail(_ data: Data) -> NSImage? {
        guard let image = thumbnail(data), let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              min(bitmap.width, bitmap.height) >= 48 else { return nil }
        return image
    }

    /// The icon decoded at no more than 128 px (it's never drawn larger than ~60 pt), so a site's 512 px favicon
    /// doesn't sit in memory at full size. Kept at its own size when smaller.
    static func thumbnail(_ data: Data, maxPixels: Int = 128) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        // An ICO can contain a 16px image first and a 256px image later. Pick the largest real
        // representation before generating the bounded thumbnail. Animated photos still use frame zero.
        let type = CGImageSourceGetType(source) as String?
        let sizes = type == "com.microsoft.ico" || type == "com.apple.icns" ? min(64, CGImageSourceGetCount(source)) : 1
        let index = (0..<sizes).max { lhs, rhs in
            func resolution(_ index: Int) -> Int {
                guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                      let width = properties[kCGImagePropertyPixelWidth] as? Int,
                      let height = properties[kCGImagePropertyPixelHeight] as? Int else { return 0 }
                return min(width, height)
            }
            return resolution(lhs) < resolution(rhs)
        } ?? 0
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { return nil }
        // Points at 2×, so it stays sharp on Retina.
        return NSImage(cgImage: image, size: NSSize(width: CGFloat(image.width) / 2, height: CGFloat(image.height) / 2))
    }

    private func writeCache(_ host: String, _ data: Data) {
        guard let file = fileURL(host), let sealed = try? AES.GCM.seal(data, using: key).combined else { return }
        try? sealed.write(to: file, options: .atomic)
    }
}
