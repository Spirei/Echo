import Foundation

/// Layout for one header spanning the window and both vault columns.
struct VaultHeaderLayout {
    static let height: CGFloat = 44
    static let controlSize: CGFloat = 32
    static let navigationSize: CGFloat = 36
    static let spacing: CGFloat = 8
    static let edgeInset: CGFloat = 16
    static let searchMaxWidth: CGFloat = 264
    static let searchGroupGap: CGFloat = 12
    static let trafficLightInset: CGFloat = 94
    static let plusInset: CGFloat = 6
    static let minimumSidebarWidth: CGFloat = 230
    static let idealSidebarWidth: CGFloat = 250
    static let maximumSidebarWidth: CGFloat = 320

    let leadingInset: CGFloat
    let searchWidth: CGFloat

    static func clampedSidebarWidth(_ width: CGFloat) -> CGFloat {
        width.isFinite ? min(maximumSidebarWidth, max(minimumSidebarWidth, width)) : idealSidebarWidth
    }

    init(width: CGFloat, sidebarWidth: CGFloat, hasNavigationButton: Bool) {
        // The toggle stays next to Add even while the sidebar slides. The global search and bell
        // have their own trailing group, so they never depend on the detail column's width.
        leadingInset = max(Self.trafficLightInset, sidebarWidth - Self.navigationSize - Self.spacing + 8)
        let fixed = 2 * Self.controlSize + 2 * Self.spacing + Self.plusInset
            + (hasNavigationButton ? Self.navigationSize + Self.spacing : 0)
        let budget = width - leadingInset - Self.edgeInset - fixed - Self.searchGroupGap
        searchWidth = min(Self.searchMaxWidth, max(Self.controlSize, budget))
    }
}
