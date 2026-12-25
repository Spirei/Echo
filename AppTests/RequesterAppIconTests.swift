import AppKit
import Synchronization
import XCTest

@MainActor
final class RequesterAppIconTests: XCTestCase {
    func testBusyIconServiceDoesNotQueueDismissedRequests() async throws {
        let paths = Mutex<[String]>([])
        let unblock = DispatchSemaphore(value: 0)
        let loader = RequesterIconLoader { path in
            XCTAssertFalse(Thread.isMainThread)
            paths.withLock { $0.append(path) }
            if path == "first" {
                XCTAssertEqual(unblock.wait(timeout: .now() + 10), .success)
            }
            return NSImage(size: NSSize(width: 16, height: 16))
        }
        func waitForResult(_ path: String) async throws {
            let timeout = ContinuousClock.now.advanced(by: .seconds(5))
            while loader.latest?.path != path, ContinuousClock.now < timeout {
                try await Task.sleep(for: .milliseconds(5))
            }
            XCTAssertEqual(loader.latest?.path, path)
        }

        loader.request("first")
        for n in 0..<1_000 { loader.request("dismissed-\(n)") }
        XCTAssertNil(loader.latest)
        unblock.signal()
        try await waitForResult("first")
        loader.request("first") // A second visible copy can reuse the last result.
        loader.request("visible")
        try await waitForResult("visible")
        XCTAssertEqual(paths.withLock { $0 }, ["first", "visible"])
    }
}
