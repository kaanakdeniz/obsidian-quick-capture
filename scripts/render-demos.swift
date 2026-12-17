import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draws workflow illustrations, not screenshots or recordings of the app.
let width = 960
let height = 540
let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("docs/images", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

let ink = color(0xeceeea)
let secondary = color(0xa6a8ab)
let green = color(0x9bc7ae)
let accentInk = color(0x183626)
let background = color(0x1b1d1f)
let surface = color(0x242628)
let raised = color(0x303235)
let line = color(0x3c3e40)

func box(_ context: CGContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
         fill: CGColor, radius: CGFloat = 8, stroke: CGColor? = nil) {
    let path = CGPath(roundedRect: CGRect(x: x, y: CGFloat(height) - y - h, width: w, height: h),
                      cornerWidth: radius, cornerHeight: radius, transform: nil)
    context.setFillColor(fill)
    context.addPath(path)
    context.fillPath()
    if let stroke {
        context.setStrokeColor(stroke)
        context.setLineWidth(1)
        context.addPath(path)
        context.strokePath()
    }
}

func text(_ context: CGContext, _ value: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 18,
          fill: CGColor = ink, mono: Bool = false) {
    let font = CTFontCreateWithName((mono ? "Menlo" : "Helvetica") as CFString, size, nil)
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): fill
    ]
    let value = NSAttributedString(string: value, attributes: attributes)
    context.textPosition = CGPoint(x: x, y: CGFloat(height) - y - size)
    CTLineDraw(CTLineCreateWithAttributedString(value), context)
}

func frame(title: String, steps: [String], active: Int, draw: (CGContext) -> Void) throws -> CGImage {
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw CocoaError(.coderInvalidValue)
    }
    box(context, 0, 0, 960, 540, fill: background, radius: 0)
    text(context, "Obsidian Quick Capture", 40, 24, size: 15, fill: secondary)
    text(context, title, 40, 56, size: 28)
    for (index, label) in steps.enumerated() {
        let x = CGFloat(40 + index * 296)
        box(context, x, 112, 280, 40, fill: index == active ? green : raised)
        text(context, "\(index + 1)  \(label)", x + 16, 122, size: 15,
             fill: index == active ? accentInk : secondary)
    }
    box(context, 40, 176, 880, 280, fill: surface, radius: 12, stroke: line)
    draw(context)
    text(context, "Illustrated workflow, generated with code. Not a screen recording.", 40, 484,
         size: 13, fill: secondary)
    guard let image = context.makeImage() else { throw CocoaError(.coderInvalidValue) }
    return image
}

func gif(_ name: String, frames: [(CGImage, Double)]) throws {
    let url = output.appendingPathComponent(name)
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString,
                                                            frames.count, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary:
        [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for (image, delay) in frames {
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyGIFDictionary:
            [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
    }
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    print("Wrote \(url.path)")
}

var captureFrames: [(CGImage, Double)] = []
let note = "## A thought for later\n\n- [ ] Start with the smallest useful version"
for index in 0..<38 {
    let step = index < 6 ? 0 : index < 32 ? 1 : 2
    let image = try frame(title: "From thought to Markdown", steps: ["Open", "Write", "Save locally"], active: step) { c in
        if step == 0 {
            text(c, "Open from anywhere", 80, 212, size: 20)
            for (index, label) in ["Control", "Option", "Space"].enumerated() {
                let x = CGFloat(80 + index * 156)
                box(c, x, 268, 140, 60, fill: raised, stroke: line)
                text(c, label, x + 24, 284, size: 20)
            }
            text(c, "Or choose Capture from the menu bar", 80, 368, size: 16, fill: secondary)
        } else if step == 1 {
            text(c, "00 - INBOX", 80, 200, size: 15, fill: secondary)
            let count = min(note.count, max(0, (index - 6) * 4))
            let visible = String(note.prefix(count))
            for (row, value) in visible.components(separatedBy: "\n").enumerated() {
                text(c, value, 80, CGFloat(244 + row * 32), size: 18, mono: true)
            }
            box(c, 684, 388, 196, 40, fill: green)
            text(c, "Save to Inbox  ⌘↵", 700, 398, size: 17, fill: accentInk)
        } else {
            text(c, "Saved locally", 80, 216, size: 24, fill: green)
            text(c, "00 - INBOX / 2026-12-17 / 001.md", 80, 276, size: 19, mono: true)
            text(c, "12:40", 80, 324, size: 16, fill: secondary, mono: true)
            text(c, "Your text follows the local capture time", 80, 380, size: 16, fill: secondary)
        }
    }
    captureFrames.append((image, index == 5 || index == 31 || index == 37 ? 2 : 0.12))
}
try gif("capture-flow.gif", frames: captureFrames)

var setupFrames: [(CGImage, Double)] = []
for step in 0..<3 {
    let image = try frame(title: "Choose your inbox on first launch",
                          steps: ["Choose a folder", "Confirm the inbox", "Start capturing"], active: step) { c in
        text(c, step == 2 ? "Your inbox is ready" : "Choose your inbox", 80, 208, size: 24)
        text(c, "Select an existing folder in your Obsidian vault", 80, 252, size: 17, fill: secondary)
        box(c, 80, 300, 800, 56, fill: raised, stroke: line)
        text(c, step == 0 ? "No folder selected" : "My vault / 00 - INBOX", 96, 316,
             size: 17, fill: step == 0 ? secondary : ink, mono: step != 0)
        box(c, 688, 388, 192, 40, fill: step == 0 ? raised : green)
        text(c, step == 0 ? "Choose…" : step == 1 ? "Start capturing" : "Ready to capture",
             704, 398, size: 17, fill: step == 0 ? secondary : accentInk)
        text(c, step == 2 ? "Notes go into dated subfolders inside your inbox" : "No default notes folder is assumed",
             80, 396, size: 16, fill: secondary)
    }
    setupFrames.append((image, 2.4))
}
try gif("first-launch.gif", frames: setupFrames)
