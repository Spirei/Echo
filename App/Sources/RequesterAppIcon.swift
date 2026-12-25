import SwiftUI

/// Icon Services can wait indefinitely for its XPC connection. Keep that wait off both the
/// main thread and the Swift task pool, and keep the caller's identity visible in the meantime.
struct RequesterAppIcon: View {
    let path: String
    @State private var loaded: (path: String, image: NSImage)?
    private static let queue = DispatchQueue(label: "Echo.requester-icons", qos: .utility)

    var body: some View {
        Group {
            if let loaded, loaded.path == path {
                Image(nsImage: loaded.image).resizable()
            } else {
                Image(systemName: "terminal").foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
        .task(id: path) {
            let image: NSImage = await withCheckedContinuation { continuation in
                Self.queue.async { [path] in
                    continuation.resume(returning: NSWorkspace.shared.icon(forFile: path))
                }
            }
            guard !Task.isCancelled else { return }
            loaded = (path, image)
        }
    }
}
