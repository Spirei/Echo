import VaultwardenAPI
import XCTest

final class AccountProfileTests: XCTestCase {
    func testProfileDisplayNameIsOptionalInCachedAndCurrentVaults() throws {
        let older = Data(#"{"profile":{"id":"demo","email":"alex@example.com","key":""},"ciphers":[]}"#.utf8)
        let named = Data(#"{"profile":{"id":"demo","email":"alex@example.com","name":"Alex","key":""},"ciphers":[]}"#.utf8)
        let cleared = Data(#"{"profile":{"id":"demo","email":"alex@example.com","name":null,"key":""},"ciphers":[]}"#.utf8)

        XCTAssertNil(try SyncResponse.decode(older).profile.name)
        XCTAssertEqual(try SyncResponse.decode(named).profile.name, "Alex")
        XCTAssertNil(try SyncResponse.decode(cleared).profile.name)
    }
}
