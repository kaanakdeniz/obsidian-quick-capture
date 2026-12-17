import AppKit
import CaptureCore
import SwiftUI

struct MarkdownShortcut {
    let key: String
    let modifiers: NSEvent.ModifierFlags
    let command: MarkdownCommand

    static let all: [MarkdownShortcut] = [
        .init(key: "b", modifiers: .command, command: .bold),
        .init(key: "i", modifiers: .command, command: .italic),
        .init(key: "k", modifiers: .command, command: .link),
        .init(key: "e", modifiers: .command, command: .inlineCode),
        .init(key: "e", modifiers: [.command, .shift], command: .codeBlock),
        .init(key: "b", modifiers: [.command, .shift], command: .quote),
        .init(key: "7", modifiers: [.command, .shift], command: .numberedList),
        .init(key: "8", modifiers: [.command, .shift], command: .bulletedList),
        .init(key: "9", modifiers: [.command, .shift], command: .checklist)
    ] + (1...6).map {
        .init(key: String($0), modifiers: [.command, .option], command: .headingLevel($0))
    }

    static func command(for event: NSEvent) -> MarkdownCommand? {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if let key = event.charactersIgnoringModifiers?.lowercased(),
           let shortcut = all.first(where: { $0.key == key && $0.modifiers == modifiers }) {
            return shortcut.command
        }
        guard !modifiers.intersection([.shift, .option]).isEmpty else { return nil }
        guard let key = event.characters(byApplyingModifiers: [])?.lowercased() else { return nil }
        return all.first { $0.key == key && $0.modifiers == modifiers }?.command
    }

    static func help(_ title: String, command: MarkdownCommand) -> String {
        let command = command == .heading ? .headingLevel(2) : command
        guard let shortcut = all.first(where: { $0.command == command }) else { return title }
        var label = ""
        if shortcut.modifiers.contains(.option) { label += "⌥" }
        if shortcut.modifiers.contains(.shift) { label += "⇧" }
        label += "⌘" + shortcut.key.uppercased()
        return "\(title) (\(label))"
    }
}

final class MarkdownEditorController: ObservableObject {
    weak var textView: NSTextView?

    func focus() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
    }

    func apply(_ command: MarkdownCommand) {
        _ = textView?.applyMarkdown(command)
    }
}

private extension NSTextView {
    func applyMarkdown(_ command: MarkdownCommand) -> Bool {
        guard isEditable, !hasMarkedText(),
              let edit = MarkdownFormatting.edit(command, text: string, selection: selectedRange()) else { return false }
        insertMarkdown(edit)
        return true
    }

    func insertMarkdown(_ edit: MarkdownEdit) {
        insertText(edit.replacement, replacementRange: edit.range)
        setSelectedRange(edit.selection)
        window?.makeFirstResponder(self)
    }
}

final class CaptureTextView: NSTextView, MarkdownShortcutHandling {
    var onImagePaste: ((CaptureImage) -> Void)?
    var imagePasteboard = NSPasteboard.general

    func performMarkdownShortcut(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, let command = MarkdownShortcut.command(for: event) {
            return applyMarkdown(command)
        }
        return false
    }

    override func paste(_ sender: Any?) {
        if let image = ClipboardImage.read(from: imagePasteboard), let onImagePaste {
            onImagePaste(image)
            return
        }
        if isEditable, !hasMarkedText(), let clipboard = imagePasteboard.string(forType: .string),
           let edit = MarkdownFormatting.linkPaste(text: string, selection: selectedRange(), clipboard: clipboard) {
            insertMarkdown(edit)
            return
        }
        super.paste(sender)
    }
}

private enum ClipboardImage {
    static func read(from pasteboard: NSPasteboard) -> CaptureImage? {
        if let data = pasteboard.data(forType: .png), NSImage(data: data) != nil {
            return CaptureImage(name: "Pasted image.png", data: data, fileExtension: "png")
        }
        if let data = pasteboard.data(forType: .tiff),
           let bitmap = NSBitmapImageRep(data: data),
           let png = bitmap.representation(using: .png, properties: [:]) {
            return CaptureImage(name: "Pasted image.png", data: png, fileExtension: "png")
        }
        for type in pasteboard.types ?? [] where type != .png && type != .tiff {
            guard let data = pasteboard.data(forType: type),
                  let image = NSImage(data: data),
                  let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let png = bitmap.representation(using: .png, properties: [:]) else { continue }
            return CaptureImage(name: "Pasted image.png", data: png, fileExtension: "png")
        }
        return nil
    }
}

struct MarkdownEditor: NSViewRepresentable {
    @Binding var text: String
    let controller: MarkdownEditorController
    let onImagePaste: (CaptureImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        let editor = CaptureTextView(frame: scroll.contentView.bounds)
        editor.delegate = context.coordinator
        editor.onImagePaste = onImagePaste
        editor.string = text
        configureMarkdownEditor(editor, in: scroll)
        scroll.documentView = editor
        controller.textView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        (scroll.documentView as? CaptureTextView)?.onImagePaste = onImagePaste
        guard let editor = scroll.documentView as? NSTextView, editor.string != text else { return }
        editor.string = text
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            text.wrappedValue = editor.string
        }
    }
}
