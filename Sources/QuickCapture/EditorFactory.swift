import AppKit

func configureMarkdownEditor(_ editor: NSTextView, in scroll: NSScrollView) {
    editor.isRichText = false
    editor.allowsUndo = true
    editor.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
    editor.textContainerInset = NSSize(width: 24, height: 20)
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = 4
    editor.defaultParagraphStyle = paragraph
    editor.textColor = .textColor
    editor.backgroundColor = .textBackgroundColor
    editor.isVerticallyResizable = true
    editor.isHorizontallyResizable = false
    editor.autoresizingMask = [.width]
    editor.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: .greatestFiniteMagnitude)
    editor.textContainer?.widthTracksTextView = true
    editor.isAutomaticQuoteSubstitutionEnabled = false
    editor.isAutomaticDashSubstitutionEnabled = false
    editor.setAccessibilityLabel("Markdown capture")
}
