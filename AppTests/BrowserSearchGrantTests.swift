import VaultwardenAPI
import XCTest

final class BrowserSearchGrantTests: XCTestCase {
    private let page = URL(string: "https://shop.example.org:8443/login?from=private#step")!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var item: VaultItem {
        VaultItem(id: "item-a", accountId: "owner", name: "Shop", username: nil, host: nil,
                  password: "synthetic", totp: nil, notes: nil, uris: ["https://shop.example.com"], favorite: false)
    }

    func testOnlyAnOriginIsKept() {
        XCTAssertEqual(BrowserSearchGrant.origin(of: page), "https://shop.example.org:8443")
        for address in ["file:///tmp/example", "ssh://host", "https://user:pass@example.org",
                        "https://example.org:0", "https://example.org:65536", "about:blank"] {
            XCTAssertNil(URL(string: address).flatMap(BrowserSearchGrant.origin), address)
        }
        XCTAssertNotEqual(BrowserRevealScope(browser: "a", origin: "https://example.org"),
                          BrowserRevealScope(browser: "b", origin: "https://example.org"))
    }

    func testRememberOnlyAppliesToTheApprovedLoginBrowserAndOrigin() throws {
        let grant = BrowserSearchGrant(origin: try XCTUnwrap(BrowserSearchGrant.origin(of: page)), browser: "browser",
                                       accountID: "owner", itemID: "item-a", expires: now.addingTimeInterval(60))
        XCTAssertTrue(grant.allows(item, browser: "browser", url: page, now: now))
        XCTAssertTrue(grant.allows(item, browser: "browser", url: page.deletingLastPathComponent(), now: now))
        XCTAssertFalse(grant.allows(item, browser: "other", url: page, now: now))
        XCTAssertFalse(grant.allows(item, browser: "browser", url: page, now: now.addingTimeInterval(60)))
        for address in ["http://shop.example.org:8443", "https://shop.example.org", "https://other.example.org:8443"] {
            XCTAssertFalse(grant.allows(item, browser: "browser", url: try XCTUnwrap(URL(string: address)), now: now))
        }
        var other = item
        other.revised = now
        XCTAssertFalse(grant.allows(other, browser: "browser", url: page, now: now))
        other = item
        other.accountId = "other"
        XCTAssertFalse(grant.allows(other, browser: "browser", url: page, now: now))
        other = item
        other.isDeleted = true
        XCTAssertFalse(grant.allows(other, browser: "browser", url: page, now: now))
        other = item
        other.archived = now
        XCTAssertFalse(grant.allows(other, browser: "browser", url: page, now: now))
    }

    func testRememberAppendsOnlyTheChosenHostAndPort() throws {
        var login = item
        let old = [WebsiteEntry(uri: "https://shop.example.com", match: URIMatch.exact.rawValue),
                   WebsiteEntry(uri: "https://shop.example.com", match: URIMatch.never.rawValue)]
        login.websiteEntries = old
        let saved = old + [try XCTUnwrap(BrowserSearchGrant.addition(page, to: login))]
        XCTAssertEqual(saved, old + [WebsiteEntry(uri: "https://shop.example.org:8443", match: URIMatch.host.rawValue)])
        login.websiteEntries = saved
        XCTAssertNil(BrowserSearchGrant.addition(page, to: login))
        XCTAssertTrue(login.matchesWebsite(host: "shop.example.org", url: page, equivalents: .none))
        XCTAssertFalse(login.matchesWebsite(host: "shop.example.org", url: URL(string: "https://shop.example.org"), equivalents: .none))
        XCTAssertFalse(login.matchesWebsite(host: "other.example.org", url: URL(string: "https://other.example.org:8443"), equivalents: .none))
    }

    func testRememberCannotWidenExistingRules() {
        for rule in [URIMatch.never.rawValue, URIMatch.startsWith.rawValue, URIMatch.exact.rawValue, 100] {
            var login = item
            login.websiteEntries = [WebsiteEntry(uri: "https://shop.example.org/restricted", match: rule)]
            XCTAssertNil(BrowserSearchGrant.addition(page, to: login))
        }
    }
}
