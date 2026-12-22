import SwiftUI

/// A visible copy action. Secret fields use the same guard and clipboard expiry as password tiles.
struct DetailCopyButton: View {
    @Environment(AppModel.self) private var model
    let value: String
    let label: String
    var guardedItem: VaultItem? = nil
    @State private var armed: Int?
    @State private var copied = false
    @State private var hovering = false

    var body: some View {
        Button(action: copy) {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .labelStyle(.iconOnly)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 32, height: 32)
                .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .foregroundStyle(hovering || copied ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        .background(Color.primary.opacity(hovering ? 0.06 : 0), in: .rect(cornerRadius: 8))
        .onHover { hovering = $0 }
        .accessibilityLabel(Text("Copy \(label)"))
        .accessibilityValue(copied ? Text("Copied") : Text(""))
        .help(copied ? Text("Copied") : Text("Copy \(label)"))
        .disabled(value.isEmpty)
        .copyTick(armed: $armed, copied: $copied)
        .onChange(of: value) {
            armed = nil
            copied = false
        }
    }

    private func copy() {
        armed = model.copyCount
        if let guardedItem {
            model.guarded(guardedItem) { model.copy(value, label: label) }
        } else {
            model.copy(value, label: label)
        }
    }
}
