import XCTest

final class VaultHeaderLayoutTests: XCTestCase {
    func testEveryCompactPaneKeepsCommandSearchAndOtherControlsVisible() {
        for width in [380.0, 400, 430, 560, 639, 640, 760, 929] {
            for navigation in [false, true] {
                let layout = VaultHeaderLayout(width: width, windowWidth: width, detailX: 0, expanded: false,
                                               compact: true, sidebarVisible: false, hasNavigationButton: navigation,
                                               listWidth: 330, detailInset: 20)
                assertFits(layout, width: width, navigation: navigation)
                XCTAssertGreaterThanOrEqual(layout.searchWidth, 100, "Search label must fit at width \(width)")
                XCTAssertEqual(layout.searchLeadingPadding, 0)
                XCTAssertEqual(layout.leadingInset, VaultHeaderLayout.trafficLightInset)
            }
        }
    }

    func testWideHeaderFitsWithSidebarShownOrHidden() {
        for windowWidth in [930.0, 1000, 1120, 1500, 1920] {
            for sidebar in [false, true] {
                let sidebarWidth = sidebar ? 320.0 : 0
                let width = windowWidth - sidebarWidth
                for expanded in [false, true] {
                    let layout = VaultHeaderLayout(width: width, windowWidth: windowWidth, detailX: sidebarWidth,
                                                   expanded: expanded, compact: false, sidebarVisible: sidebar,
                                                   hasNavigationButton: !sidebar, listWidth: 330, detailInset: 20)
                    assertFits(layout, width: width, navigation: !sidebar)
                    XCTAssertGreaterThanOrEqual(layout.searchWidth, 220)
                }
            }
        }
    }

    private func assertFits(_ layout: VaultHeaderLayout, width: CGFloat, navigation: Bool,
                            file: StaticString = #filePath, line: UInt = #line) {
        let occupied = layout.leadingInset + VaultHeaderLayout.edgeInset
            + 2 * VaultHeaderLayout.controlSize + 2 * VaultHeaderLayout.spacing + VaultHeaderLayout.plusInset
            + (navigation ? VaultHeaderLayout.navigationSize + VaultHeaderLayout.spacing : 0)
            + layout.searchLeadingPadding + layout.searchWidth
        XCTAssertLessThanOrEqual(occupied, width + 0.001, file: file, line: line)
    }
}
