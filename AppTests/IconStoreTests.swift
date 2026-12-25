import AppKit
import CryptoKit
import Observation
import XCTest
import VaultwardenAPI

@MainActor
final class IconStoreTests: XCTestCase {
    @MainActor private final class Toggle {
        var enabled = true
    }
    private var directories: [URL] = []
    private let environment = ServerEnvironment.bitwardenUS

    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        directories.append(url)
        return url
    }

    override func tearDown() async throws {
        for url in directories { try? FileManager.default.removeItem(at: url) }
        directories = []
    }

    private func png(pixels: Int = 128) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                  isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: pixels * 4, bitsPerPixel: 32)!
        rep.bitmapData!.initialize(repeating: 127, count: rep.bytesPerRow * rep.pixelsHigh)
        return rep.representation(using: .png, properties: [:])!
    }

    private func eventually(_ predicate: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !predicate(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(2)) }
        XCTAssertTrue(predicate(), file: file, line: line)
    }

    func testDiagnosticStoreDoesNotUseIconServicesOrPersistentCustomFiles() throws {
        let store = IconStore.diagnostic()
        store.makeSession = {
            XCTFail("Opening or refreshing a demo item must not contact an icon service")
            return .shared
        }
        let id = IconStore.customKey(account: "demo", itemID: "example")
        store.request(host: "example.org", environment: environment)
        store.refresh(host: "example.org", environment: environment)
        let avatar = "account-avatar:demo"
        for key in [id, avatar] {
            try store.setCustom(png(), for: key)
            XCTAssertTrue(store.hasCustomIcon(for: key))
            XCTAssertNil(store.customData(for: key))
            XCTAssertThrowsError(try store.setCustom(Data([0]), for: key))
            XCTAssertTrue(store.hasCustomIcon(for: key))
        }
        try store.setCustom(nil, for: id)
        XCTAssertFalse(store.hasCustomIcon(for: id))
        XCTAssertTrue(store.hasCustomIcon(for: avatar))
        store.clearMemory()
        store.requestCustom(avatar)
        XCTAssertFalse(store.hasCustomIcon(for: avatar))
        XCTAssertTrue(store.images.isEmpty)
    }

    func testMissingCustomDirectoryCannotSilentlyDiscardPersistentChanges() throws {
        let store = IconStore(cacheDir: try directory(), key: SymmetricKey(size: .bits256), iconsEnabled: { true })
        let id = IconStore.customKey(account: "personal", itemID: "example")
        XCTAssertThrowsError(try store.setCustom(png(), for: id))
        XCTAssertFalse(store.hasCustomIcon(for: id))
    }

    func testLRUBudgetAndEncryptedDiskRefill() async throws {
        let dir = try directory(), key = SymmetricKey(size: .bits256), data = png()
        var downloads = 0
        let store = IconStore(memoryBudget: 2 * 128 * 128 * 4, cacheDir: dir, key: key, iconsEnabled: { true }) { url, _ in
            let placeholder = url.path.contains("echo-no-icon.invalid")
            if !placeholder { downloads += 1 }
            return (placeholder ? Data([0]) : data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        for host in ["a.test", "b.test"] {
            store.request(host: host, environment: environment)
            await eventually { store.images[host] != nil }
        }
        XCTAssertNotNil(store.image(for: "a.test")) // a is now most recently used
        store.request(host: "c.test", environment: environment)
        await eventually { store.images["c.test"] != nil }
        XCTAssertNil(store.images["b.test"])
        XCTAssertNotNil(store.images["a.test"])
        XCTAssertLessThanOrEqual(store.memoryCost, store.memoryBudget)
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 3)
        for file in files {
            XCTAssertFalse(file.lastPathComponent.contains(".test"))
            let encrypted = try Data(contentsOf: file)
            XCTAssertNotEqual(encrypted, data)
            XCTAssertEqual(try AES.GCM.open(AES.GCM.SealedBox(combined: encrypted), using: key), data)
        }
        store.request(host: "b.test", environment: environment)
        XCTAssertNotNil(store.images["b.test"])
        XCTAssertEqual(downloads, 3, "An evicted entry must refill from disk")
        store.clearMemory()
        XCTAssertTrue(store.images.isEmpty)
        XCTAssertEqual(store.memoryCost, 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 3)
        store.request(host: "b.test", environment: environment)
        XCTAssertNotNil(store.image(for: "b.test"))
        XCTAssertEqual(downloads, 3, "A memory miss must refill from encrypted disk without a download")
        store.clear()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 0)
    }

    func testClearRejectsLateTaskAndDoesNotRemoveReplacementRequest() async throws {
        let dir = try directory(), data = png()
        var pending: [CheckedContinuation<(Data, URLResponse), any Error>] = []
        let store = IconStore(cacheDir: dir, key: SymmetricKey(size: .bits256), iconsEnabled: { true }) { url, _ in
            if url.path.contains("echo-no-icon.invalid") {
                return (Data([0]), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            // Deliberately ignores cancellation: generation checks must still reject this result.
            return try await withCheckedThrowingContinuation { pending.append($0) }
        }
        store.request(host: "a.test", environment: environment)
        await eventually { pending.count == 1 }
        store.clearMemory()
        store.request(host: "a.test", environment: environment)
        await eventually { pending.count == 2 }
        let response = HTTPURLResponse(url: URL(string: "https://example.test")!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        pending[0].resume(returning: (data, response))
        // A MainActor round trip allows the old task's completion to run.
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertTrue(store.images.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
        store.request(host: "a.test", environment: environment)
        XCTAssertEqual(pending.count, 2)
        pending[1].resume(returning: (data, response))
        await eventually { store.images["a.test"] != nil }
        XCTAssertEqual(pending.count, 2)
    }

    func testManyHostsStayWithinBudgetAndClearOnDisable() async throws {
        let data = png()
        let toggle = Toggle()
        let store = IconStore(cacheDir: try directory(), key: SymmetricKey(size: .bits256),
                              iconsEnabled: { toggle.enabled }) { url, _ in
            return (url.path.contains("echo-no-icon.invalid") ? Data([0]) : data,
                    HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        XCTAssertEqual(store.memoryBudget, 6 * 1024 * 1024)
        for i in 0..<1000 {
            let host = "site\(i).test"
            store.request(host: host, environment: environment)
            await eventually { store.images[host] != nil }
            XCTAssertLessThanOrEqual(store.memoryCost, store.memoryBudget)
        }
        print("ICON_BUDGET hosts=1000 unboundedRGBABytes=65536000 retained=\(store.images.count) decodedBytes=\(store.memoryCost) budget=\(store.memoryBudget)")
        XCTAssertLessThan(store.images.count, 1000)
        toggle.enabled = false
        store.clearMemory()
        store.request(host: "site0.test", environment: environment)
        XCTAssertTrue(store.images.isEmpty)
    }

    func testDisableRejectsInFlightResultWithoutWritingDisk() async throws {
        let dir = try directory(), data = png()
        let toggle = Toggle()
        var pending: CheckedContinuation<(Data, URLResponse), any Error>?
        let store = IconStore(cacheDir: dir, key: SymmetricKey(size: .bits256), iconsEnabled: { toggle.enabled }) { url, _ in
            if url.path.contains("echo-no-icon.invalid") {
                return (Data([0]), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            return try await withCheckedThrowingContinuation { pending = $0 }
        }
        store.request(host: "disabled.test", environment: environment)
        await eventually { pending != nil }
        toggle.enabled = false
        let response = HTTPURLResponse(url: URL(string: "https://example.test")!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        pending?.resume(returning: (data, response))
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertTrue(store.images.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
        toggle.enabled = true
        pending = nil
        store.request(host: "disabled.test", environment: environment)
        await eventually { pending != nil } // disabled result must not poison the negative cache
        pending?.resume(returning: (data, response))
        await eventually { store.images["disabled.test"] != nil }
    }

    func testImageLargerThanBudgetIsNotRetainedButIsSavedOnDisk() async throws {
        let dir = try directory(), data = png()
        let store = IconStore(memoryBudget: 1, cacheDir: dir, key: SymmetricKey(size: .bits256), iconsEnabled: { true }) { url, _ in
            return (url.path.contains("echo-no-icon.invalid") ? Data([0]) : data,
                    HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        store.request(host: "oversize.test", environment: environment)
        await eventually { (try? FileManager.default.contentsOfDirectory(atPath: dir.path).count) == 1 }
        XCTAssertTrue(store.images.isEmpty)
        XCTAssertEqual(store.memoryCost, 0)
        store.request(host: "oversize.test", environment: nil)
        XCTAssertTrue(store.images.isEmpty)
        XCTAssertEqual(store.memoryCost, 0)
    }

    func testClearWhileAwaitingPlaceholderRejectsOldGeneration() async throws {
        let dir = try directory(), data = png()
        var placeholders: [CheckedContinuation<(Data, URLResponse), any Error>] = []
        let store = IconStore(cacheDir: dir, key: SymmetricKey(size: .bits256), iconsEnabled: { true }) { url, _ in
            if url.path.contains("echo-no-icon.invalid") {
                return try await withCheckedThrowingContinuation { placeholders.append($0) }
            }
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        store.request(host: "waiting.test", environment: environment)
        await eventually { placeholders.count == 1 }
        store.clearMemory()
        store.request(host: "waiting.test", environment: environment)
        await eventually { placeholders.count == 2 }
        let response = HTTPURLResponse(url: URL(string: "https://example.test")!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        placeholders[0].resume(returning: (Data([0]), response))
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertTrue(store.images.isEmpty)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
        placeholders[1].resume(returning: (Data([0]), response))
        await eventually { store.images["waiting.test"] != nil }
    }

    /// A view showing one site's icon must not redraw when another site's icon arrives or is evicted: a page with
    /// hundreds of rows otherwise redraws every icon on each load (issue #296).
    func testObservingOneHostIgnoresOtherHosts() async throws {
        let data = png()
        let store = IconStore(memoryBudget: 2 * 128 * 128 * 4, cacheDir: try directory(), key: SymmetricKey(size: .bits256),
                              iconsEnabled: { true }) { url, _ in
            (url.path.contains("echo-no-icon.invalid") ? Data([0]) : data,
             HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        final class Flag: @unchecked Sendable { var fired = false }
        func watch(_ host: String) -> Flag {
            let flag = Flag()
            withObservationTracking { _ = store.image(for: host) } onChange: { flag.fired = true }
            return flag
        }

        let a = watch("a.test")
        store.request(host: "b.test", environment: environment)
        await eventually { store.images["b.test"] != nil }
        XCTAssertFalse(a.fired, "another host's icon arriving")

        store.request(host: "a.test", environment: environment)
        await eventually { store.images["a.test"] != nil }
        XCTAssertTrue(a.fired, "its own icon arriving")

        // c evicts the least recently used (b); a view on a stays put, a view on b hears it. Reading an icon marks it
        // used, so a is watched last.
        let b = watch("b.test"), stillA = watch("a.test")
        store.request(host: "c.test", environment: environment)
        await eventually { store.images["c.test"] != nil }
        XCTAssertNil(store.image(for: "b.test"))
        XCTAssertTrue(b.fired, "its own icon evicted")
        XCTAssertFalse(stillA.fired, "another host evicted")

        let cleared = watch("a.test")
        store.clearMemory()
        XCTAssertTrue(cleared.fired)
        XCTAssertNil(store.image(for: "a.test"))
    }

    func testCustomIconsPersistAcrossCacheClearAndAreAccountScoped() throws {
        let cache = try directory(), custom = try directory(), key = SymmetricKey(size: .bits256)
        let store = IconStore(cacheDir: cache, key: key, customDir: custom, iconsEnabled: { true })
        let a = IconStore.customKey(account: "a", itemID: "same")
        let b = IconStore.customKey(account: "b", itemID: "same")
        let avatar = "account-avatar:a", data = png()
        try store.setCustom(data, for: a)
        try store.setCustom(data, for: b)
        try store.setCustom(data, for: avatar)
        store.clear()
        XCTAssertNil(store.image(for: a))
        XCTAssertEqual(store.customData(for: a), data)
        store.requestCustom(a)
        XCTAssertNotNil(store.image(for: a))
        try store.setCustom(nil, for: a)
        XCTAssertNil(store.customData(for: a))
        XCTAssertNil(store.image(for: a))
        store.forgetCustomIcons(account: "a")
        XCTAssertNil(store.customData(for: avatar))
        XCTAssertEqual(store.customData(for: b), data)
    }

    func testThumbnailDownsamplesBeforeCaching() throws {
        let image = try XCTUnwrap(IconStore.thumbnail(png(pixels: 512)))
        let bitmap = try XCTUnwrap(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        XCTAssertEqual(bitmap.width, 128)
        XCTAssertEqual(bitmap.height, 128)
    }

    func testWebsiteIconUsesTheLetterFallbackForTinyImages() {
        XCTAssertNil(IconStore.websiteThumbnail(png(pixels: 16)))
        XCTAssertNil(IconStore.websiteThumbnail(png(pixels: 32)))
        XCTAssertNotNil(IconStore.websiteThumbnail(png(pixels: 64)))
        XCTAssertNotNil(IconStore.thumbnail(png(pixels: 16))) // explicit uploads are still accepted
    }

    func testWebsiteIconChoosesLargestICORepresentation() throws {
        let representations = [png(pixels: 16), png(pixels: 128)]
        var ico = Data([0, 0, 1, 0, 2, 0])
        var offset: UInt32 = 6 + 16 * 2
        for (pixels, image) in zip([16, 128], representations) {
            ico.append(contentsOf: [UInt8(pixels), UInt8(pixels), 0, 0, 1, 0, 32, 0])
            var length = UInt32(image.count).littleEndian, location = offset.littleEndian
            withUnsafeBytes(of: &length) { ico.append(contentsOf: $0) }
            withUnsafeBytes(of: &location) { ico.append(contentsOf: $0) }
            offset += UInt32(image.count)
        }
        for image in representations { ico.append(image) }
        let decoded = try XCTUnwrap(IconStore.websiteThumbnail(ico))
        let bitmap = try XCTUnwrap(decoded.cgImage(forProposedRect: nil, context: nil, hints: nil))
        XCTAssertEqual(bitmap.width, 128)
        XCTAssertEqual(bitmap.height, 128)
    }

    func testThumbnailRejectsUndecodableInput() {
        XCTAssertNil(IconStore.thumbnail(Data([1, 2, 3])))
    }
}
