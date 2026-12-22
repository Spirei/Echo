import SwiftUI

/// Language-specific miniature landmarks. A neutral harbor is used for languages whose own landmarks
/// have not been included; choosing a language never downloads artwork or uses network location.
enum SidebarSceneRegion: String, CaseIterable {
    case shanghai, fuji, newYork, harbor

    init(language: String) {
        switch language.lowercased().replacingOccurrences(of: "_", with: "-").split(separator: "-").first {
        case "zh": self = .shanghai
        case "ja": self = .fuji
        case "en": self = .newYork
        default: self = .harbor
        }
    }

    var artwork: String {
        switch self {
        case .shanghai: "SidebarSceneShanghai"
        case .fuji: "SidebarSceneFuji"
        case .newYork: "SidebarSceneNewYork"
        case .harbor: "SidebarSceneHarbor"
        }
    }

    var vehicle: String {
        switch self {
        case .shanghai, .harbor: "SidebarSceneFerry"
        case .fuji: "SidebarSceneTrain"
        case .newYork: "SidebarSceneTaxi"
        }
    }

    var vehicleWidth: CGFloat {
        switch self {
        case .shanghai, .harbor: 42
        case .fuji: 67
        case .newYork: 33
        }
    }

    var vehicleHeight: CGFloat {
        switch self {
        case .shanghai, .harbor: 18
        case .fuji: 18
        case .newYork: 13
        }
    }

    var duration: Double { self == .fuji ? 3.6 : 5.2 }

    var languageCode: String {
        switch self {
        case .shanghai: "zh-Hans"
        case .fuji: "ja"
        case .newYork: "en"
        case .harbor: ""
        }
    }
}

/// Overrides used only by synthetic scene snapshots, without changing the real language preference.
struct SidebarScenePreview {
    let region: SidebarSceneRegion
    var elapsed: Double = 1.45
}

extension EnvironmentValues {
    @Entry var sidebarScenePreview: SidebarScenePreview?
}

/// One finite trip along the bottom of the account's miniature scene. The miniature itself is static;
/// only the independent vehicles and birds redraw during a short active playback.
struct SidebarTravelScene: View {
    let region: SidebarSceneRegion
    let playbackTrigger: Int
    let active: Bool

    @Environment(\.colorScheme) private var scheme
    @Environment(\.reduceMotion) private var reduceMotion
    @Environment(\.sidebarScenePreview) private var preview
    @State private var visible = false
    @State private var running = false
    @State private var start = Date()
    @State private var request = 0
    @State private var played = false

    static let height: CGFloat = 114

    var body: some View {
        Button(action: requestPlayback) {
            GeometryReader { geo in
                let size = geo.size
                ZStack(alignment: .bottomTrailing) {
                    Image(region.artwork)
                        .resizable().scaledToFit()
                        .frame(width: min(160, size.width * 0.56), height: size.height - 7, alignment: .bottomTrailing)
                        .offset(x: 3, y: -6)
                    route(size: size)
                    if let preview {
                        movingDetails(size: size, elapsed: preview.elapsed)
                    } else if reduceMotion || !Motion.plays {
                        movingDetails(size: size, elapsed: 1.45)
                    } else if running && visible && active {
                        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                            movingDetails(size: size, elapsed: max(0, context.date.timeIntervalSince(start)))
                        }
                    } else {
                        birds(size: size, elapsed: 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Play scene animation"))
        .disabled(!active || reduceMotion)
        .accessibilityHidden(reduceMotion || !active)
        .background {
            WindowVisibilityProbe(visible: $visible, needsActiveApp: true)
                .allowsHitTesting(false)
        }
        .onChange(of: visible) { _, now in
            if now && active && !played {
                played = true
                requestPlayback()
            } else if !now {
                running = false
                request += 1
            }
        }
        .onChange(of: active) { _, now in
            if now { played = true; requestPlayback() }
            else { running = false; request += 1 }
        }
        .onChange(of: reduceMotion) { _, reduced in
            if reduced { running = false; request += 1 }
        }
        .onChange(of: scheme) { _, _ in requestPlayback() }
        .onChange(of: playbackTrigger) { _, _ in requestPlayback() }
        .onChange(of: region) { _, _ in requestPlayback() }
        .task(id: request) {
            guard active, visible, !reduceMotion, Motion.plays, preview == nil else { running = false; return }
            played = true
            start = .now
            running = true
            try? await Task.sleep(for: .seconds(region.duration))
            guard !Task.isCancelled else { return }
            running = false
        }
        .onDisappear { running = false }
    }

    private func requestPlayback() {
        guard active, visible, !reduceMotion, Motion.plays else { return }
        request += 1
    }

    private func route(size: CGSize) -> some View {
        Canvas { context, _ in
            let width = size.width, bottom = size.height
            switch region {
            case .newYork:
                let rect = CGRect(x: 0, y: bottom - 8, width: width, height: 5)
                context.fill(Path(rect), with: .color(scheme == .dark ? Color.white.opacity(0.12) : Color.gray.opacity(0.70)))
                var lane = Path(); lane.move(to: CGPoint(x: 0, y: rect.midY)); lane.addLine(to: CGPoint(x: width, y: rect.midY))
                context.stroke(lane, with: .color(Color.white.opacity(scheme == .dark ? 0.28 : 0.65)), style: StrokeStyle(lineWidth: 0.6, dash: [7, 6]))
            case .fuji:
                var rails = Path()
                for y in [bottom - 8, bottom - 4] {
                    rails.move(to: CGPoint(x: 0, y: y)); rails.addLine(to: CGPoint(x: width, y: y))
                }
                context.stroke(rails, with: .color(.secondary.opacity(0.65)), lineWidth: 0.7)
                var sleepers = Path()
                for x in stride(from: CGFloat(1), to: width, by: 6) {
                    sleepers.move(to: CGPoint(x: x, y: bottom - 8)); sleepers.addLine(to: CGPoint(x: x, y: bottom - 4))
                }
                context.stroke(sleepers, with: .color(.secondary.opacity(0.44)), lineWidth: 0.6)
            case .shanghai, .harbor:
                let y = bottom - 9
                let water = Path(CGRect(x: 0, y: y, width: width, height: 7))
                context.fill(water, with: .linearGradient(Gradient(colors: [Color.brand.opacity(0.18), .clear]),
                                                           startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: bottom)))
                var ripples = Path(); ripples.move(to: CGPoint(x: 0, y: y + 2)); ripples.addLine(to: CGPoint(x: width, y: y + 2))
                context.stroke(ripples, with: .color(Color.secondary.opacity(0.30)), style: StrokeStyle(lineWidth: 0.6, dash: [14, 10]))
            }
        }
        .accessibilityHidden(true)
    }

    private func movingDetails(size: CGSize, elapsed: Double) -> some View {
        let progress = min(1, max(0, elapsed / region.duration))
        let travel = size.width + region.vehicleWidth
        let x = -region.vehicleWidth / 2 + progress * travel
        let y = size.height - (region == .shanghai || region == .harbor ? 2 : 6) - region.vehicleHeight / 2
        return ZStack {
            birds(size: size, elapsed: elapsed)
            Image(region.vehicle).resizable().scaledToFit()
                .frame(width: region.vehicleWidth, height: region.vehicleHeight)
                .position(x: x, y: y)
            if region == .newYork {
                let other = min(1, max(0, (elapsed - 0.55) / (region.duration - 0.55)))
                Image(region.vehicle).resizable().scaledToFit()
                    .frame(width: region.vehicleWidth * 0.87, height: region.vehicleHeight * 0.87)
                    .scaleEffect(x: -1, y: 1)
                    .position(x: size.width + region.vehicleWidth / 2 - other * travel, y: y + 1)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func birds(size: CGSize, elapsed: Double) -> some View {
        Canvas { context, _ in
            let origin = CGPoint(x: size.width * 0.53 + sin(elapsed * 0.65) * 6, y: 26 + sin(elapsed) * 2)
            let positions: [CGPoint] = [.init(x: 0, y: 9), .init(x: 10, y: 2), .init(x: 21, y: 7), .init(x: 31, y: -2)]
            for (index, offset) in positions.enumerated() {
                let x = origin.x + offset.x, y = origin.y + offset.y
                let lift = sin(elapsed * 4 + Double(index)) * 0.7
                var wing = Path(); wing.move(to: CGPoint(x: x - 2, y: y - lift)); wing.addQuadCurve(to: CGPoint(x: x, y: y + 1), control: CGPoint(x: x - 1, y: y - 1)); wing.addQuadCurve(to: CGPoint(x: x + 2, y: y - lift), control: CGPoint(x: x + 1, y: y - 1))
                context.stroke(wing, with: .color(Color.secondary.opacity(0.45)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
