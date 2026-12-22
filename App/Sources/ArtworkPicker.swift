import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Account and item artwork share the same picker and confirmation, with a preview
/// that matches the shape and insets used in the vault.
enum ArtworkKind: Equatable {
    case avatar, item

    var title: LocalizedStringKey {
        switch self {
        case .avatar: "Change avatar"
        case .item: "Change icon"
        }
    }

    var restoreTitle: String {
        switch self {
        case .avatar: String(localized: "Restore default avatar")
        case .item: String(localized: "Restore default icon")
        }
    }

    var confirmTitle: LocalizedStringKey {
        self == .avatar ? "Use avatar" : "Use icon"
    }

    @MainActor
    func choose() async throws -> NSImage? {
        guard let data = try await CustomIconPicker.choose(maxPixels: 1024),
              let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        return image
    }
}

/// Show the same camera affordance when hovering over any editable avatar or item icon.
struct ArtworkPickerButton<Artwork: View>: View {
    let kind: ArtworkKind
    @AppStorage(Pref.itemIconStyle) private var itemIconStyle = ItemIconStyle.circle
    let hasCustom: Bool
    var refresh: (() -> Void)? = nil
    let apply: (NSImage?) throws -> Void
    @ViewBuilder var artwork: () -> Artwork

    @State private var candidate: NSImage?
    @State private var previewing = false
    @State private var choosing = false
    @State private var hovering = false
    @State private var problem: String?

    private var entries: [ActionMenuEntry] {
        var choices = [
            ActionMenuEntry(title: String(localized: "Choose image…"), symbol: "photo.on.rectangle") {
                Task { await chooseImage() }
            }
        ]
        if let refresh {
            choices.append(ActionMenuEntry(title: String(localized: "Refresh website icon"),
                                           symbol: "arrow.clockwise", run: refresh))
        }
        if hasCustom {
            choices.append(ActionMenuEntry(title: kind.restoreTitle, symbol: "arrow.uturn.backward",
                                           separatorBefore: true) { save(nil) })
        }
        return choices
    }

    var body: some View {
        Button {
            Task { await chooseImage() }
        } label: {
            artwork()
                .overlay {
                    GeometryReader { geometry in
                        let size = min(geometry.size.width, geometry.size.height)
                        let shape = kind == .item ? itemIconStyle.shape(size: size) : ItemIconStyle.roundedSquare.shape(size: size)
                        ZStack {
                            shape.fill(.black.opacity(0.42))
                            Image(systemName: "camera.fill")
                                .font(.system(size: min(20, max(13, size * 0.32)), weight: .medium))
                                .foregroundStyle(.white)
                        }
                        .opacity(hovering ? 1 : 0)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .fixedSize()
        .onHover { hovering = $0 }
        .contextMenu {
            ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                if entry.separatorBefore { Divider() }
                Button(action: entry.run) { Label(entry.title, systemImage: entry.symbol) }
            }
        }
        .disabled(choosing)
        .accessibilityLabel(Text(kind.title))
        .help(Text(kind.title))
        .sheet(isPresented: $previewing, onDismiss: { candidate = nil }) {
            if let candidate {
                ArtworkConfirmation(kind: kind, image: candidate,
                                    cancel: { previewing = false },
                                    confirm: { save($0) },
                                    failure: { problem = $0.localizedDescription; previewing = false })
            }
        }
        .alert("Could not change image", isPresented: Binding(
            get: { problem != nil }, set: { if !$0 { problem = nil } }
        )) { Button("OK") { problem = nil } } message: { Text(problem ?? "") }
    }

    @MainActor
    private func chooseImage() async {
        guard !choosing else { return }
        choosing = true
        defer { choosing = false }
        do {
            if let image = try await kind.choose() {
                candidate = image
                previewing = true
            }
        } catch { problem = error.localizedDescription }
    }

    private func save(_ image: NSImage?) {
        previewing = false
        do { try apply(image) }
        catch { problem = error.localizedDescription }
    }
}

/// Crop geometry is expressed in fractions of the square viewport, independent of
/// the UI size and the output resolution.
struct ArtworkCrop {
    let source: CGSize
    let fillsSquare: Bool
    var zoom: CGFloat = 1
    var offset: CGSize = .zero

    var imageSize: CGSize {
        let scale = (fillsSquare ? 1 / min(source.width, source.height) : 1 / max(source.width, source.height)) * zoom
        return CGSize(width: source.width * scale, height: source.height * scale)
    }

    func clamped(_ proposed: CGSize) -> CGSize {
        let limitX = max(0, (imageSize.width - 1) / 2)
        let limitY = max(0, (imageSize.height - 1) / 2)
        return CGSize(width: min(limitX, max(-limitX, proposed.width)),
                      height: min(limitY, max(-limitY, proposed.height)))
    }

    @MainActor
    func render(_ image: NSImage) throws -> NSImage {
        guard let bitmap = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let pixels = 512
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let tile = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        context.clip(to: tile)
        let size = imageSize
        let position = clamped(offset)
        context.interpolationQuality = .high
        context.draw(bitmap, in: CGRect(
            x: tile.midX + (position.width - size.width / 2) * tile.width,
            y: tile.midY + (-position.height - size.height / 2) * tile.height,
            width: size.width * tile.width, height: size.height * tile.height
        ))
        guard let result = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        return NSImage(cgImage: result, size: NSSize(width: pixels / 2, height: pixels / 2))
    }
}

private struct ArtworkConfirmation: View {
    @AppStorage(Pref.itemIconStyle) private var itemIconStyle = ItemIconStyle.circle
    let kind: ArtworkKind
    let image: NSImage
    let cancel: () -> Void
    let confirm: (NSImage) -> Void
    let failure: (Error) -> Void

    @State private var zoom: CGFloat = 1
    @State private var offset = CGSize.zero
    @GestureState private var drag = CGSize.zero
    private let workSize: CGFloat = 192

    private var crop: ArtworkCrop {
        ArtworkCrop(source: image.size, fillsSquare: kind != .item, zoom: zoom,
                    offset: CGSize(width: offset.width + drag.width / workSize,
                                   height: offset.height + drag.height / workSize))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(kind.title)
                .font(.system(size: 16, weight: .semibold))
            HStack(alignment: .center, spacing: 20) {
                cropEditor
                VStack(alignment: .leading, spacing: 14) {
                    Text("Zoom").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    Slider(value: $zoom, in: 1...4)
                        .accessibilityLabel(Text("Zoom"))
                        .onChange(of: zoom) { _, _ in offset = crop.clamped(offset) }
                    Text("Preview").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        preview(58)
                        preview(38)
                        preview(24)
                    }
                    .accessibilityHidden(true)
                    Button("Recenter") {
                        zoom = 1
                        offset = .zero
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.brand)
                }
                .frame(width: 176, alignment: .leading)
            }
            Divider()
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", action: cancel)
                    .buttonStyle(.appSecondary)
                    .keyboardShortcut(.cancelAction)
                Button(kind.confirmTitle) {
                    do { confirm(try crop.render(image)) }
                    catch { failure(error) }
                }
                .buttonStyle(.appPrimary)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 464)
    }

    private var cropEditor: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.045))
            clippedImage(workSize)
            GridLines()
                .stroke(.white.opacity(0.35), lineWidth: 0.5)
                .clipShape(mask)
                .allowsHitTesting(false)
        }
        .frame(width: workSize, height: workSize)
        .overlay(mask.stroke(.white.opacity(0.5), lineWidth: 1))
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0)
            .updating($drag) { value, state, _ in state = value.translation }
            .onEnded { value in
                offset = crop.clamped(CGSize(width: offset.width + value.translation.width / workSize,
                                             height: offset.height + value.translation.height / workSize))
            })
        .accessibilityLabel(Text("Image position"))
        .accessibilityScrollAction { edge in
            let step: CGFloat = 0.06
            var proposed = offset
            switch edge {
            case .top: proposed.height -= step
            case .bottom: proposed.height += step
            case .leading: proposed.width -= step
            case .trailing: proposed.width += step
            }
            offset = crop.clamped(proposed)
        }
    }

    private var mask: AnyShape {
        (kind == .item ? itemIconStyle : .roundedSquare).shape(size: workSize)
    }

    private func clippedImage(_ size: CGFloat) -> some View {
        let geometry = crop.imageSize
        let position = crop.clamped(crop.offset)
        return Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: size * geometry.width, height: size * geometry.height)
            .offset(x: size * position.width, y: size * position.height)
            .frame(width: size, height: size)
            .clipped()
            .clipShape((kind == .item ? itemIconStyle : .roundedSquare).shape(size: size))
    }

    @ViewBuilder
    private func preview(_ size: CGFloat) -> some View {
        switch kind {
        case .avatar:
            clippedImage(size)
        case .item:
            clippedImage(itemIconStyle.artworkSize(in: size))
                .frame(width: size, height: size)
                .background(.white, in: itemIconStyle.shape(size: size))
                .clipShape(itemIconStyle.shape(size: size))
        }
    }

    private struct GridLines: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            for fraction in [1.0 / 3, 2.0 / 3] {
                let x = rect.width * fraction, y = rect.height * fraction
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: rect.height))
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: rect.width, y: y))
            }
            return path
        }
    }
}
