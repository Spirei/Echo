import XCTest
import TriCrypto
import VaultwardenAPI

final class PasskeySaveTargetTests: XCTestCase {
    private func login(_ id: String, user: String?, passkey: Bool = false) -> VaultItem {
        VaultItem(id: id, name: "Amazon", username: user, host: nil, password: "pw", totp: nil, notes: nil,
                  uris: ["https://www.amazon.com"], favorite: false, hasPasskey: passkey)
    }

    // Issue #294: the sheet started on "New login", so a passkey for a site you had a login for landed in a new item.
    func testPicksTheOnlyLoginForTheSite() {
        XCTAssertEqual(PasskeySaveTarget.suggested(userName: "me@example.com", among: [login("a", user: "me@example.com")]), "a")
        XCTAssertEqual(PasskeySaveTarget.suggested(userName: "+1 555 0100", among: [login("a", user: "me@example.com")]), "a")
        XCTAssertEqual(PasskeySaveTarget.suggested(userName: "", among: [login("a", user: nil)]), "a")
    }

    func testPicksTheLoginWithTheSameUsername() {
        let items = [login("a", user: "kid@example.com"), login("b", user: "Me@Example.com")]
        XCTAssertEqual(PasskeySaveTarget.suggested(userName: "me@example.com", among: items), "b")
    }

    func testNewLoginWhenItIsSomeoneElsesAccount() {
        XCTAssertNil(PasskeySaveTarget.suggested(userName: "new@example.com", among: [login("a", user: "me@example.com")]))
    }

    func testNewLoginWhenSeveralAndNoneMatch() {
        let items = [login("a", user: "kid@example.com"), login("b", user: "me@example.com")]
        XCTAssertNil(PasskeySaveTarget.suggested(userName: "+1 555 0100", among: items))
    }

    func testNeverReplacesAPasskeyForYou() {
        XCTAssertNil(PasskeySaveTarget.suggested(userName: "me@example.com", among: [login("a", user: "me@example.com", passkey: true)]))
        XCTAssertNil(PasskeySaveTarget.suggested(userName: "", among: []))
    }

    func testRetryRequiresTheSameCredentialAndPrivateKey() throws {
        let credential = try Passkey.register(rpId: "example.com", userName: "test", userHandle: Data([1]),
                                              clientDataHash: Data(repeating: 1, count: 32), algorithms: [-7]).credential
        var saved = login("a", user: "test", passkey: true)
        saved.passkeys = [credential]
        XCTAssertEqual(PasskeySaveTarget.confirmedItem(for: credential, among: [saved])?.id, "a")
        var different = credential
        different.keyValue = "different-key"
        XCTAssertNil(PasskeySaveTarget.confirmedItem(for: different, among: [saved]))
        saved.isDeleted = true
        XCTAssertNil(PasskeySaveTarget.confirmedItem(for: credential, among: [saved]))
    }

    func testNewPasskeyAndURLRuleAreNotHiddenByUnchangedRevision() throws {
        let original = login("a", user: "test")
        var current = original
        current.websiteEntries = [WebsiteEntry(uri: "https://www.amazon.com", match: 5)]
        XCTAssertNotEqual(original, current)
        XCTAssertTrue(PasskeySaveTarget.canReplace(original: original, current: current))
        let credential = try Passkey.register(rpId: "example.com", userName: "test", userHandle: Data([1]),
                                              clientDataHash: Data(repeating: 1, count: 32), algorithms: [-7]).credential
        current.hasPasskey = true
        current.passkeys = [credential]
        XCTAssertFalse(PasskeySaveTarget.canReplace(original: original, current: current))
        var changedCounter = current
        changedCounter.passkeys[0].counter += 1
        XCTAssertNotEqual(current, changedCounter)
    }

}
