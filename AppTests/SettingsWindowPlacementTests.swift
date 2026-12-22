import XCTest

final class SettingsWindowPlacementTests: XCTestCase {
    private let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let parent = CGRect(x: 100, y: 100, width: 1000, height: 700)
    private let size = CGSize(width: 820, height: 640)

    func testFirstOpeningCentersOnVault() {
        XCTAssertEqual(SettingsWindowPlacement.origin(size: size, parent: parent, fallback: display, screens: [display], saved: nil),
                       CGPoint(x: 190, y: 130))
    }

    func testSavedPositionOnConnectedDisplayIsRetained() {
        let second = CGRect(x: 1440, y: 0, width: 1280, height: 900)
        XCTAssertEqual(SettingsWindowPlacement.origin(size: size, parent: parent, fallback: display, screens: [display, second], saved: [1600, 120]),
                       CGPoint(x: 1600, y: 120))
    }

    func testDisconnectedDisplayUsesVaultCenter() {
        XCTAssertEqual(SettingsWindowPlacement.origin(size: size, parent: parent, fallback: display, screens: [display], saved: [1600, 120]),
                       CGPoint(x: 190, y: 130))
    }

    func testSavedPositionClampsToVisibleScreen() {
        XCTAssertEqual(SettingsWindowPlacement.origin(size: size, parent: parent, fallback: display, screens: [display], saved: [1100, 500]),
                       CGPoint(x: 620, y: 260))
    }
}
