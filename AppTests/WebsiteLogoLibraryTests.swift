import XCTest

final class WebsiteLogoLibraryTests: XCTestCase {
    func testKnownDomainsAndSpecificSubdomains() {
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "STEAMCOMMUNITY.COM."), "site-steam")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "store.steampowered.com"), "site-steam")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "mail.google.com"), "site-gmail")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "accounts.google.com"), "site-google")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "gitee.com"), "site-gitee")
    }

    func testNewCatalogAndServiceSpecificDomains() {
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "115.com"), "site-115")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "www.sspai.com"), "site-sspai")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "passport.jd.com"), "site-jd")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "www.v2ex.com"), "site-v2ex")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "pan.baidu.com"), "site-baidupan")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: "drive.google.com"), "site-googledrive")
        XCTAssertEqual(WebsiteLogoLibrary.assetName(for: " longbridge.com. "), "site-longbridge")
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "customer.vercel.app"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "customer.netlify.app"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "customer.workers.dev"))
    }

    func testUnrecognizedAndLookalikeDomains() {
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "fake-steamcommunity.com"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "steamcommunity.com.example.net"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "github.io"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: "unrecognized.example"))
        XCTAssertNil(WebsiteLogoLibrary.assetName(for: nil))
    }
}
