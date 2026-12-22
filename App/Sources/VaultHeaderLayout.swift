import Foundation

/// Layout for one header spanning the window and both vault columns.
struct VaultHeaderLayout {
    static let height: CGFloat = 44
    static let controlSize: CGFloat = 32
    static let navigationSize: CGFloat = controlSize
    static let spacing: CGFloat = 8
    static let edgeInset: CGFloat = 16
    static let searchMaxWidth: CGFloat = 264
    static let searchGroupGap: CGFloat = 12
    static let trafficLightInset: CGFloat = 94
    static let sidebarPanelTopInset: CGFloat = 26
    static let expandedToggleTopInset: CGFloat = sidebarPanelTopInset + 4
    static let sidebarPanelCornerRadius: CGFloat = 16
    static let sidebarToggleTrailingInset: CGFloat = 14
    static let expandedAddInset: CGFloat = 14
    static let minimumSidebarWidth: CGFloat = 230
    static let idealSidebarWidth: CGFloat = 250
    static let maximumSidebarWidth: CGFloat = 320

    let leadingInset: CGFloat
    let searchWidth: CGFloat
    let plusLeadingPadding: CGFloat

    static func clampedSidebarWidth(_ width: CGFloat) -> CGFloat {
        width.isFinite ? min(maximumSidebarWidth, max(minimumSidebarWidth, width)) : idealSidebarWidth
    }

    static func navigationLeadingInset(sidebarWidth: CGFloat) -> CGFloat {
        max(trafficLightInset, sidebarWidth - navigationSize - sidebarToggleTrailingInset)
    }

    init(width: CGFloat, sidebarWidth: CGFloat, hasNavigationButton: Bool) {
        // The toggle stays next to Add even while the sidebar slides. The global search and bell
        // have their own trailing group, so they never depend on the detail column's width.
        leadingInset = Self.navigationLeadingInset(sidebarWidth: sidebarWidth)
        // On a wide window the toggle is fully inside the sidebar and Add stays over the list.
        // When collapsed the two controls share normal toolbar spacing.
        plusLeadingPadding = sidebarWidth > 0 && hasNavigationButton
            ? max(0, sidebarWidth + Self.expandedAddInset - leadingInset - Self.navigationSize - Self.spacing)
            : 0
        let fixed = 2 * Self.controlSize + 2 * Self.spacing + plusLeadingPadding
            + (hasNavigationButton ? Self.navigationSize + Self.spacing : 0)
        let budget = width - leadingInset - Self.edgeInset - fixed - Self.searchGroupGap
        searchWidth = min(Self.searchMaxWidth, max(Self.controlSize, budget))
    }
}
