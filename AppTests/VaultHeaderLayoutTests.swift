import XCTest

final class VaultHeaderLayoutTests: XCTestCase {
    func testCompactHeaderKeepsSearchAndBellVisible() {
        for width in [380.0, 400, 430, 560, 639, 640, 760, 929] {
            for navigation in [false, true] {
                let layout = VaultHeaderLayout(width: width, sidebarWidth: 0, hasNavigationButton: navigation)
                assertFits(layout, width: width, navigation: navigation)
                XCTAssertGreaterThanOrEqual(layout.searchWidth, 100)
                XCTAssertEqual(layout.leadingInset, VaultHeaderLayout.trafficLightInset)
            }
        }
    }

    func testWideHeaderLimitsSearchIndependentOfSidebar() {
        for windowWidth in [930.0, 1000, 1120, 1500, 1920] {
            for sidebarWidth in stride(from: 0.0, through: 320.0, by: 10.0) {
                let layout = VaultHeaderLayout(width: windowWidth, sidebarWidth: sidebarWidth, hasNavigationButton: true)
                assertFits(layout, width: windowWidth, navigation: true)
                XCTAssertEqual(layout.searchWidth, VaultHeaderLayout.searchMaxWidth)
                XCTAssertEqual(layout.leadingInset, max(VaultHeaderLayout.trafficLightInset,
                    sidebarWidth - VaultHeaderLayout.navigationSize - VaultHeaderLayout.sidebarToggleTrailingInset))
            }
        }
    }

    func testExpandedToggleStaysInsideSidebarAndCollapsedToggleSharesAddSpacing() {
        for sidebarWidth in [230.0, 250, 320] {
            let layout = VaultHeaderLayout(width: 1120, sidebarWidth: sidebarWidth, hasNavigationButton: true)
            let toggleRight = layout.leadingInset + VaultHeaderLayout.navigationSize
            XCTAssertEqual(toggleRight, sidebarWidth - VaultHeaderLayout.sidebarToggleTrailingInset)
            XCTAssertEqual(toggleRight + VaultHeaderLayout.spacing + layout.plusLeadingPadding,
                           sidebarWidth + VaultHeaderLayout.expandedAddInset)
        }
        let collapsed = VaultHeaderLayout(width: 1120, sidebarWidth: 0, hasNavigationButton: true)
        XCTAssertEqual(collapsed.plusLeadingPadding, 0)
        XCTAssertEqual(VaultHeaderLayout.navigationSize, VaultHeaderLayout.controlSize)
    }

    private func assertFits(_ layout: VaultHeaderLayout, width: CGFloat, navigation: Bool,
                            file: StaticString = #filePath, line: UInt = #line) {
        let occupied = layout.leadingInset + VaultHeaderLayout.edgeInset
            + 2 * VaultHeaderLayout.controlSize + 2 * VaultHeaderLayout.spacing + layout.plusLeadingPadding
            + (navigation ? VaultHeaderLayout.navigationSize + VaultHeaderLayout.spacing : 0)
            + VaultHeaderLayout.searchGroupGap + layout.searchWidth
        XCTAssertLessThanOrEqual(occupied, width + 0.001, file: file, line: line)
    }
}
