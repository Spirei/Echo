import Foundation

enum SettingsWindowPlacement {
    static func origin(size: CGSize, parent: CGRect?, fallback: CGRect?, screens: [CGRect], saved: [Double]?) -> CGPoint {
        let center = parent ?? fallback ?? CGRect(origin: .zero, size: size)
        var origin = CGPoint(x: center.midX - size.width / 2, y: center.midY - size.height / 2)
        var screen = fallback

        if let saved, saved.count == 2, saved.allSatisfy(\.isFinite) {
            let candidate = CGPoint(x: saved[0], y: saved[1])
            let frame = CGRect(origin: candidate, size: size)
            func area(on screen: CGRect) -> CGFloat {
                let intersection = screen.intersection(frame)
                return intersection.isNull ? 0 : intersection.width * intersection.height
            }
            if let display = screens.max(by: { area(on: $0) < area(on: $1) }), area(on: display) > 0 {
                origin = candidate
                screen = display
            }
        }

        if let screen {
            origin.x = min(max(origin.x, screen.minX), max(screen.minX, screen.maxX - size.width))
            origin.y = min(max(origin.y, screen.minY), max(screen.minY, screen.maxY - size.height))
        }
        return origin
    }
}
