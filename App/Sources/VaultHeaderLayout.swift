import Foundation

/// A responsive header measured from the actual detail column. Give up the alignment gap before shrinking
/// the command search, and always budget for the navigation, new item and notification controls.
struct VaultHeaderLayout {
    static let height: CGFloat = 44
    static let controlSize: CGFloat = 32
    static let navigationSize: CGFloat = 36
    static let spacing: CGFloat = 8
    static let edgeInset: CGFloat = 8
    static let trafficLightInset: CGFloat = 94
    static let plusInset: CGFloat = 6

    let leadingInset: CGFloat
    let searchWidth: CGFloat
    let searchLeadingPadding: CGFloat

    init(width: CGFloat, windowWidth: CGFloat, detailX: CGFloat, expanded: Bool,
         compact: Bool, sidebarVisible: Bool, hasNavigationButton: Bool, listWidth: CGFloat, detailInset: CGFloat) {
        leadingInset = compact || !sidebarVisible ? Self.trafficLightInset : Self.edgeInset
        let fixed = 2 * Self.controlSize + 2 * Self.spacing + Self.plusInset
            + (hasNavigationButton ? Self.navigationSize + Self.spacing : 0)
        let budget = max(Self.controlSize, width - leadingInset - Self.edgeInset - fixed)

        if compact {
            searchWidth = min(width < 560 ? 190 : 360, budget)
            searchLeadingPadding = 0
        } else {
            let alignment = max(0, listWidth + detailInset - Self.plusInset - Self.controlSize
                                - (sidebarVisible ? 0 : Self.navigationSize + Self.spacing))
            let available = max(Self.controlSize, budget - min(alignment, max(0, budget - 220)))
            searchWidth = min(520, expanded ? budget : available)
            let desired = expanded
                ? windowWidth / 2 - detailX - leadingInset - searchWidth / 2 - Self.plusInset - Self.controlSize
                    - (sidebarVisible ? Self.spacing : Self.navigationSize + 2 * Self.spacing)
                : alignment
            searchLeadingPadding = min(max(0, desired), max(0, budget - searchWidth))
        }
    }
}
