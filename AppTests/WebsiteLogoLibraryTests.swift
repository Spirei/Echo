import XCTest

final class WebsiteLogoLibraryTests: XCTestCase {
    func testKnownDomainsAndSpecificSubdomains() {
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "STEAMCOMMUNITY.COM."), "site-steam")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "store.steampowered.com"), "site-steam")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "mail.google.com"), "site-gmail")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "accounts.google.com"), "site-google")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "gitee.com"), "site-gitee")
    }

    func testUnrecognizedAndLookalikeDomains() {
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "fake-steamcommunity.com"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "steamcommunity.com.example.net"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "github.io"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "unrecognized.example"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: nil))
    }
}
