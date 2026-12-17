import AppKit
import CaptureCore
import SwiftUI

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

let app = NSApplication.shared
for symbol in ["checklist", "text.quote", "chevron.left.forwardslash.chevron.right", "curlybraces"] {
    check(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil,
          "toolbar symbol \(symbol) must be available")
}
let window = CaptureWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                           styleMask: [.titled], backing: .buffered, defer: false)
let scroll = NSScrollView(frame: window.contentView!.bounds)
let textView = CaptureTextView(frame: scroll.bounds)
configureMarkdownEditor(textView, in: scroll)
scroll.documentView = textView
window.contentView = scroll
let controller = MarkdownEditorController()
controller.textView = textView
textView.string = "one\ntwo"
check(window.makeFirstResponder(textView), "the editor must accept focus")
let imagePasteboard = NSPasteboard(name: NSPasteboard.Name("CaptureImageChecks-\(UUID().uuidString)"))
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
bitmap.setColor(NSColor(calibratedRed: 1, green: 0, blue: 0, alpha: 1), atX: 0, y: 0)
let pngData = bitmap.representation(using: .png, properties: [:])!
var pastedImages: [CaptureImage] = []
textView.onImagePaste = { pastedImages.append($0) }
textView.imagePasteboard = imagePasteboard
textView.string = "clipboard stays out of the editor"
imagePasteboard.clearContents()
check(imagePasteboard.setData(pngData, forType: .png), "the private pasteboard must accept PNG data")
textView.paste(nil)
check(textView.string == "clipboard stays out of the editor" && pastedImages.count == 1
      && pastedImages[0].data == pngData,
      "pasting a PNG image must add an attachment without changing the text")
imagePasteboard.clearContents()
check(imagePasteboard.setData(bitmap.tiffRepresentation!, forType: .tiff),
      "the private pasteboard must accept TIFF data")
textView.paste(nil)
check(pastedImages.count == 2 && pastedImages[1].fileExtension == "png"
      && NSImage(data: pastedImages[1].data) != nil,
      "pasting a TIFF image must create a valid PNG attachment")
textView.string = "one\ntwo"
textView.setSelectedRange(NSRange(location: 0, length: 7))
guard let undo = textView.undoManager else { fatalError("editor must support undo") }
undo.removeAllActions()
undo.groupsByEvent = false
undo.beginUndoGrouping()
controller.apply(.checklist)
undo.endUndoGrouping()
check(textView.string == "- [ ] one\n- [ ] two", "checklist must format selected lines")
check(textView.selectedRange() == NSRange(location: 0, length: 19), "checklist must retain selection")
undo.undo()
check(textView.string == "one\ntwo", "undo must restore the source before toolbar formatting")
undo.redo()
check(textView.string == "- [ ] one\n- [ ] two", "redo must restore toolbar formatting")
undo.groupsByEvent = true
textView.setSelectedRange(NSRange(location: textView.string.utf16.count, length: 0))
controller.apply(.codeBlock)
check(textView.string.hasSuffix("\n```\n\n```"), "code block must begin on a new line")
check(textView.selectedRange().length == 0 &&
      (textView.string as NSString).substring(with: NSRange(location: textView.selectedRange().location - 4, length: 4)) == "```\n",
      "code-block caret must be inside the fences")

func press(_ characters: String, keyCode: UInt16, modifiers: NSEvent.ModifierFlags = .command) -> Bool {
    let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                characters: characters, charactersIgnoringModifiers: characters,
                                isARepeat: false, keyCode: keyCode)!
    return window.performKeyEquivalent(with: event)
}

let shortcutCases: [(String, UInt16, NSEvent.ModifierFlags, String)] = [
    ("b", 11, .command, "**note**"),
    ("i", 34, .command, "*note*"),
    ("k", 40, .command, "[note](url)"),
    ("e", 14, .command, "`note`"),
    ("E", 14, [.command, .shift], "```\nnote\n```"),
    ("B", 11, [.command, .shift], "> note"),
    ("&", 26, [.command, .shift], "1. note"),
    ("*", 28, [.command, .shift], "- note"),
    ("(", 25, [.command, .shift], "- [ ] note")
] + zip(["¡", "™", "£", "¢", "∞", "§"], [UInt16(18), 19, 20, 21, 23, 22]).enumerated().map {
    ($0.element.0, $0.element.1, [.command, .option], String(repeating: "#", count: $0.offset + 1) + " note")
}
for (characters, code, modifiers, expected) in shortcutCases {
    textView.string = "note"
    textView.setSelectedRange(NSRange(location: 0, length: 4))
    check(press(characters, keyCode: code, modifiers: modifiers), "formatting shortcut \(characters) must be handled")
    check(textView.string == expected, "formatting shortcut must insert \(expected)")
}
textView.string = "one\ntwo"
textView.setSelectedRange(NSRange(location: 0, length: 7))
check(press("*", keyCode: 28, modifiers: [.command, .shift]) && textView.string == "- one\n- two",
      "list shortcuts must format every selected line")
textView.string = "📝"
textView.setSelectedRange(NSRange(location: 0, length: 2))
undo.removeAllActions()
undo.groupsByEvent = false
undo.beginUndoGrouping()
check(press("b", keyCode: 11), "Cmd+B must format selected Unicode text")
undo.endUndoGrouping()
check(textView.string == "**📝**" && textView.selectedRange() == NSRange(location: 2, length: 2),
      "bold shortcut must preserve the selected Unicode text")
check(press("z", keyCode: 6) && textView.string == "📝", "Cmd+Z must undo shortcut formatting")
check(press("Z", keyCode: 6, modifiers: [.command, .shift]) && textView.string == "**📝**",
      "Cmd+Shift+Z must redo shortcut formatting")
undo.groupsByEvent = true
textView.string = ""
textView.setSelectedRange(NSRange(location: 0, length: 0))
check(press("i", keyCode: 34) && textView.string == "**"
      && textView.selectedRange() == NSRange(location: 1, length: 0),
      "italic shortcut without a selection must place the caret between markers")
imagePasteboard.clearContents()
check(imagePasteboard.setString("https://example.com/guide", forType: .string),
      "the private pasteboard must accept a web URL")
textView.string = "Read the guide"
textView.setSelectedRange(NSRange(location: 5, length: 9))
undo.removeAllActions()
undo.groupsByEvent = false
undo.beginUndoGrouping()
check(press("v", keyCode: 9), "Cmd+V must handle a URL pasted over selected text")
undo.endUndoGrouping()
check(textView.string == "Read [the guide](https://example.com/guide)" && textView.selectedRange().length == 0,
      "URL paste must use the selected text as its label")
check(press("z", keyCode: 6) && textView.string == "Read the guide", "URL paste must support undo")
check(press("Z", keyCode: 6, modifiers: [.command, .shift])
      && textView.string == "Read [the guide](https://example.com/guide)", "URL paste must support redo")
undo.groupsByEvent = true
let unchanged = textView.string
_ = press("b", keyCode: 11, modifiers: [.command, .control])
check(textView.string == unchanged, "extra modifiers must not trigger Markdown formatting")
textView.setMarkedText("composing", selectedRange: NSRange(location: 9, length: 0),
                       replacementRange: textView.selectedRange())
let composing = textView.string
_ = press("b", keyCode: 11)
check(textView.string == composing, "formatting must not interrupt marked text")
textView.unmarkText()
window.makeFirstResponder(nil)
let unfocused = textView.string
_ = press("b", keyCode: 11)
check(textView.string == unfocused, "formatting shortcuts must not edit an unfocused capture")
print("Markdown editor checks passed.")
