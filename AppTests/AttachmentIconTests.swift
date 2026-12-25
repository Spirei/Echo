import AppKit
import XCTest

final class AttachmentIconTests: XCTestCase {
    func testExtensionUsesOnlyTheFinalSuffix() {
        for (file, symbol) in [
            ("扫描件.PdF", "doc.richtext"), ("report.docx", "doc.text"), ("sheet.csv", "tablecells"),
            ("photo.HeIc", "photo"), ("clip.mov", "film"), ("voice.m4a", "waveform"),
            ("backup.tar.gz", "doc.zipper"), ("photo.png.exe", "doc"),
            ("", "doc"), (".env", "doc"), ("no extension", "doc"), ("file.", "doc")
        ] {
            XCTAssertEqual(AttachmentIcon.symbol(for: file), symbol, file)
        }
    }

    func testAttachmentSymbolsAreAvailableOnMac() {
        for file in ["file", "a.pdf", "a.md", "a.xlsx", "a.png", "a.mp4", "a.wav", "a.zip"] {
            let symbol = AttachmentIcon.symbol(for: file)
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }
}
