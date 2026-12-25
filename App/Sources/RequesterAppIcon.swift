import SwiftUI

/// Icon Services may never return. Only one lookup can occupy a worker and no view waits on it.
/// A completion lets visible views retry without queuing the requests of dismissed prompts.
@MainActor @Observable
final class RequesterIconLoader {
    private let queue = DispatchQueue(label: "Echo.requester-icons", qos: .utility)
    private let lookup: @Sendable (String) -> NSImage
    private var busy = false
    private(set) var latest: (path: String, image: NSImage)?

    init(lookup: @escaping @Sendable (String) -> NSImage = { NSWorkspace.shared.icon(forFile: $0) }) {
        self.lookup = lookup
    }

    func request(_ path: String) {
        guard !busy, latest?.path != path else { return }
        busy = true
        queue.async { [lookup] in
            let image = lookup(path)
            DispatchQueue.main.async {
                self.latest = (path, image)
                self.busy = false
            }
        }
    }
}

struct RequesterAppIcon: View {
    let path: String
    @State private var loaded: (path: String, image: NSImage)?
    private static let loader = RequesterIconLoader()

    var body: some View {
        Group {
            if let loaded, loaded.path == path {
                Image(nsImage: loaded.image).resizable()
            } else {
                Image(systemName: "terminal").foregroundStyle(.secondary)
            }
        }
        .accessibilityHidden(true)
        .onChange(of: path, initial: true) { refresh() }
        .onChange(of: Self.loader.latest?.path) { refresh() }
    }

    private func refresh() {
        guard loaded?.path != path else { return }
        if let latest = Self.loader.latest, latest.path == path {
            loaded = latest
        } else {
            Self.loader.request(path)
        }
    }
}
