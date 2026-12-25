import SwiftUI

/// Rendering an encrypted attachment must not open a file or wait for Icon Services.
struct AttachmentIcon: View {
    let fileName: String
    let size: CGFloat

    var body: some View {
        Image(systemName: Self.symbol(for: fileName))
            .font(.system(size: size * 0.72, weight: .medium))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(.secondary)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    nonisolated static func symbol(for name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": "doc.richtext"
        case "txt", "md", "rtf", "doc", "docx", "odt", "pages": "doc.text"
        case "csv", "xls", "xlsx", "ods", "numbers": "tablecells"
        case "jpg", "jpeg", "heic", "heif", "png", "gif", "webp", "svg", "tif", "tiff", "avif": "photo"
        case "mov", "mp4", "m4v", "mkv", "webm": "film"
        case "mp3", "wav", "m4a", "aac", "flac", "ogg": "waveform"
        case "zip", "7z", "rar", "tar", "gz", "xz", "bz2": "doc.zipper"
        default: "doc"
        }
    }
}
