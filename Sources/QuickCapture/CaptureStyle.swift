import AppKit
import SwiftUI

enum CaptureStyle {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
            return NSColor(srgbRed: 0.24, green: 0.46, blue: 0.36, alpha: 1)
        }
        return NSColor(srgbRed: 0.14, green: 0.36, blue: 0.30, alpha: 1)
    })
}
