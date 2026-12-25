import VaultwardenAPI
import XCTest

final class SendDownloadTests: XCTestCase {
    private var file: SendItem {
        SendItem(id: "sample", accountId: "owner", accessId: "link", kind: .file, name: "Example",
                 hideText: false, fileName: "Example.pdf", fileId: "file", keyMaterial: Data([1]),
                 accessCount: 0, hasPassword: false, disabled: false)
    }

    func testAvailabilityTracksTheRecipientsAccess() {
        XCTAssertTrue(file.canDownloadFile)
        let restrictions: [(inout SendItem) -> Void] = [
            { $0.kind = .text }, { $0.kind = .item }, { $0.disabled = true }, { $0.fileId = nil },
            { $0.fileId = "" }, { $0.expirationDate = .distantPast }, { $0.deletionDate = .distantPast },
            { $0.authType = SendAuthType.email }, { $0.authType = 99 }, { $0.maxAccessCount = 0 },
        ]
        for restrict in restrictions {
            var unavailable = file
            restrict(&unavailable)
            XCTAssertFalse(unavailable.canDownloadFile)
        }
    }

    func testPasswordMayBeReportedByEitherServerField() {
        var sample = file
        XCTAssertFalse(sample.requiresDownloadPassword)
        sample.authType = SendAuthType.password
        XCTAssertTrue(sample.requiresDownloadPassword && sample.canDownloadFile)
        sample.authType = SendAuthType.none
        sample.hasPassword = true
        XCTAssertTrue(sample.requiresDownloadPassword && sample.canDownloadFile)
    }

    func testTheLastViewStillBelongsToTheDownloadedFile() {
        var sample = file
        sample.maxAccessCount = 1
        XCTAssertTrue(sample.canDownloadFile)
        sample.accessCount = 1
        XCTAssertFalse(sample.canDownloadFile)
        XCTAssertTrue(sample.isSameFile(as: file))
        sample.keyMaterial = Data([2])
        XCTAssertFalse(sample.isSameFile(as: file))
        sample = file
        sample.accountId = "other"
        XCTAssertFalse(sample.isSameFile(as: file))
        sample = file
        sample.fileId = "changed"
        XCTAssertFalse(sample.isSameFile(as: file))
    }
}
