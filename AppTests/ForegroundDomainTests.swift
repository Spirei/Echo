import VaultwardenAPI
import XCTest

final class ForegroundDomainTests: XCTestCase {
    func testPreparedMatcherPreservesFrontTabRules() {
        let domains = EquivalentDomains(groups: [["example.com", "other.test"], ["other.test", "third.test"]])
        let matches = domains.matcher(for: "Shop.Example.com")
        XCTAssertTrue(matches(login("EXAMPLE.COM")))
        XCTAssertTrue(matches(login("login.shop.example.com")))
        XCTAssertTrue(matches(login("auth.OTHER.test")))
        XCTAssertFalse(matches(login("notexample.com")))
        XCTAssertFalse(matches(login("third.test")), "Overlapping groups must not chain")
        let sites = ["example.com", "child.example.com", "other.test", "third.test", "unrelated.test"]
        for site in sites {
            let prepared = domains.matcher(for: site)
            for host in sites {
                XCTAssertEqual(prepared(login(host)), domains.matches(itemHost: host, site: site))
            }
        }
    }

    // Issue #346: Bitwarden's default match detection.
    func testEquivalentSitesBelongOnlyToTheAccountThatConfiguredThem() {
        let scopes = EquivalentDomains(byAccount: [
            "personal": .none,
            "work": EquivalentDomains(groups: [["example.com", "other.test"]])
        ])
        let matches = scopes.matcher(for: "login.other.test")
        var item = login("https://www.example.com")
        item.accountId = "work"
        XCTAssertTrue(matches(item))
        XCTAssertTrue(scopes.related(to: "www.example.com", accountID: item.accountId).contains("other.test"))
        for account in ["personal", "missing", ""] {
            item.accountId = account
            XCTAssertFalse(matches(item))
            XCTAssertTrue(scopes.related(to: "www.example.com", accountID: account).isEmpty)
            XCTAssertTrue(scopes.matches(item, site: "login.example.com"))
        }
        XCTAssertEqual(scopes.related(to: "www.example.com"), [])
    }

    func testBaseDomainMatchesSiblingSubdomains() {
        let none = EquivalentDomains.none
        XCTAssertTrue(none.matches(login("https://www.example.com"), site: "login.example.com"))
        XCTAssertTrue(none.matches(login("https://www.example.co.uk/a"), site: "id.example.co.uk"))
        XCTAssertFalse(none.matches(login("https://example.co.uk"), site: "other.co.uk"))
        XCTAssertFalse(none.matches(login("https://alice.github.io"), site: "bob.github.io"), "Shared hosting: different owners")
        XCTAssertFalse(none.matches(login("http://192.168.1.10"), site: "192.168.1.11"))
    }

    private func offered(_ website: String, _ match: URIMatch, on page: String) -> Bool {
        var item = login(website)
        item.websiteEntries = [WebsiteEntry(uri: website, match: match.rawValue)]
        let url = URL(string: page)!
        return EquivalentDomains(groups: [["example.com", "other.test"]]).matches(item, site: url.host()!, page: url)
    }

    func testMatchDetection() {
        XCTAssertTrue(offered("https://www.example.com", .domain, on: "https://login.example.com/"))
        XCTAssertTrue(offered("https://www.example.com", .host, on: "https://www.example.com/any"))
        XCTAssertFalse(offered("https://www.example.com", .host, on: "https://login.example.com/"))
        XCTAssertFalse(offered("https://example.com", .host, on: "https://other.test/"), "Shared sign-ins widen the default only")
        XCTAssertFalse(offered("https://example.com:8443", .host, on: "https://example.com/"))
        XCTAssertTrue(offered("https://example.com:443", .host, on: "https://example.com/"))
        XCTAssertTrue(offered("https://example.com/app", .startsWith, on: "https://example.com/app/login"))
        XCTAssertFalse(offered("https://example.com/app", .startsWith, on: "https://example.com/blog"))
        XCTAssertFalse(offered("https://example.com", .startsWith, on: "https://example.com.evil.test/"))
        XCTAssertTrue(offered("https://example.com", .exact, on: "https://example.com/"))
        XCTAssertFalse(offered("https://example.com/login", .exact, on: "https://example.com/login?next=1"))
        XCTAssertTrue(offered(#"^https://(a|b)\.example\.com/"#, .regularExpression, on: "https://b.example.com/x"))
        XCTAssertFalse(offered(#"^https://(a|b)\.example\.com/"#, .regularExpression, on: "https://c.example.com/x"))
        XCTAssertFalse(offered("(", .regularExpression, on: "https://example.com/"), "A broken pattern matches nothing")
        XCTAssertFalse(offered("https://example.com", .never, on: "https://example.com/"))
    }

    func testIncompleteOrInconsistentPageInformationCannotMatchRestrictedRules() {
        let address = "https://www.example.com/login"
        let page = URL(string: address)!
        for match in [URIMatch.exact.rawValue, URIMatch.startsWith.rawValue, URIMatch.regularExpression.rawValue, 99] {
            var item = login(address)
            item.websiteEntries = [WebsiteEntry(uri: address, match: match)]
            XCTAssertFalse(item.matchesWebsite(host: "www.example.com", equivalents: .none))
            XCTAssertFalse(item.matchesWebsite(host: "example.com", url: page, equivalents: .none))
            if match == 99 { XCTAssertFalse(item.matchesWebsite(host: "www.example.com", url: page, equivalents: .none)) }
        }
        XCTAssertFalse(EquivalentDomains.none.matches(login("ssh://root@www.example.com"), site: "www.example.com", page: page))
    }

    func testEachWebsiteHasItsOwnMatchDetection() {
        var item = login("https://www.example.com")
        item.websiteEntries = [WebsiteEntry(uri: "https://www.example.com", match: URIMatch.never.rawValue), WebsiteEntry(uri: "https://shop.example.com")]
        item.uris.append("https://shop.example.com")
        XCTAssertTrue(EquivalentDomains.none.matches(item, site: "login.example.com"), "The other website is on the default")
    }

    private func login(_ site: String) -> VaultItem {
        VaultItem(id: site, name: site, username: nil, host: nil, password: "x", totp: nil, notes: nil, uris: [site], favorite: false)
    }
}
