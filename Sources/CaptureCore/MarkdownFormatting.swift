import Foundation

public enum MarkdownCommand: Equatable {
    case bold, italic, heading, headingLevel(Int), bulletedList, numberedList, checklist, quote, inlineCode, codeBlock, link
}

public struct MarkdownEdit {
    public let range: NSRange
    public let replacement: String
    public let selection: NSRange
}

public enum MarkdownFormatting {
    public static func linkPaste(text: String, selection: NSRange, clipboard: String) -> MarkdownEdit? {
        let value = clipboard.trimmingCharacters(in: .whitespacesAndNewlines)
        guard selection.length > 0, value.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let components = URLComponents(string: value),
              let scheme = components.scheme?.lowercased(), ["https", "http"].contains(scheme),
              components.host?.isEmpty == false, let url = components.url,
              let link = edit(.link, text: text, selection: selection) else { return nil }
        let selected = (text as NSString).substring(with: link.range)
        guard selected.rangeOfCharacter(from: .newlines) == nil else { return nil }
        let label = selected.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
        let destination = url.absoluteString.replacingOccurrences(of: "(", with: "%28")
            .replacingOccurrences(of: ")", with: "%29")
        let replacement = "[\(label)](\(destination))"
        return MarkdownEdit(range: link.range, replacement: replacement,
                            selection: NSRange(location: link.range.location + replacement.utf16.count, length: 0))
    }

    public static func edit(_ command: MarkdownCommand, text: String, selection: NSRange) -> MarkdownEdit? {
        let source = text as NSString
        guard selection.location != NSNotFound, selection.location <= source.length,
              selection.length <= source.length - selection.location,
              Range(selection, in: text) != nil else { return nil }
        func splitsSurrogate(_ offset: Int) -> Bool {
            guard offset > 0, offset < source.length else { return false }
            return (0xD800...0xDBFF).contains(Int(source.character(at: offset - 1)))
                && (0xDC00...0xDFFF).contains(Int(source.character(at: offset)))
        }
        guard !splitsSurrogate(selection.location), !splitsSurrogate(NSMaxRange(selection)) else { return nil }

        switch command {
        case .bold, .italic:
            let marker = command == .bold ? "**" : "*"
            let selected = source.substring(with: selection)
            let width = (marker as NSString).length
            return MarkdownEdit(range: selection, replacement: marker + selected + marker,
                                selection: NSRange(location: selection.location + width, length: selection.length))
        case .link:
            let selected = source.substring(with: selection)
            let label = selection.length == 0 ? "link text" : selected
            let replacement = "[\(label)](url)"
            let newSelection = selection.length == 0
                ? NSRange(location: selection.location + 1, length: (label as NSString).length)
                : NSRange(location: selection.location + 1 + (label as NSString).length + 2, length: 3)
            return MarkdownEdit(range: selection, replacement: replacement, selection: newSelection)
        case .inlineCode, .codeBlock:
            let selected = source.substring(with: selection)
            var longest = 0
            var current = 0
            for character in selected {
                if character == "`" {
                    current += 1
                    longest = max(longest, current)
                } else { current = 0 }
            }
            if command == .inlineCode {
                let marker = String(repeating: "`", count: max(1, longest + 1))
                let padded = selected.hasPrefix("`") || selected.hasSuffix("`")
                    || (selected.hasPrefix(" ") && selected.hasSuffix(" ")
                        && selected.contains(where: { $0 != " " }))
                let padding = padded ? " " : ""
                let replacement = marker + padding + selected + padding + marker
                return MarkdownEdit(range: selection, replacement: replacement,
                                    selection: NSRange(location: selection.location + (marker + padding).utf16.count,
                                                       length: selection.length))
            }
            let marker = String(repeating: "`", count: max(3, longest + 1))
            let before = selection.location > 0 && source.character(at: selection.location - 1) != 10 ? "\n" : ""
            let end = NSMaxRange(selection)
            let after = end < source.length && source.character(at: end) != 10 ? "\n" : ""
            let prefix = before + marker + "\n"
            let lineEnding = selected.hasSuffix("\n") ? "" : "\n"
            return MarkdownEdit(range: selection, replacement: prefix + selected + lineEnding + marker + after,
                                selection: NSRange(location: selection.location + prefix.utf16.count,
                                                   length: selection.length))
        case .heading, .headingLevel, .bulletedList, .numberedList, .checklist, .quote:
            if case .headingLevel(let level) = command, !(1...6).contains(level) { return nil }
            let startLine = source.lineRange(for: NSRange(location: selection.location, length: 0))
            let lastLocation = selection.length == 0 ? selection.location : NSMaxRange(selection) - 1
            let endLine = source.lineRange(for: NSRange(location: lastLocation, length: 0))
            let range = NSRange(location: startLine.location, length: NSMaxRange(endLine) - startLine.location)
            var replacement = ""
            var position = range.location
            var lineNumber = 1
            repeat {
                let line = source.lineRange(for: NSRange(location: position, length: 0))
                let prefix: String
                switch command {
                case .heading: prefix = "## "
                case .headingLevel(let level): prefix = String(repeating: "#", count: level) + " "
                case .bulletedList: prefix = "- "
                case .numberedList: prefix = "\(lineNumber). "
                case .checklist: prefix = "- [ ] "
                case .quote: prefix = "> "
                default: return nil
                }
                replacement += prefix + source.substring(with: line)
                lineNumber += 1
                position = NSMaxRange(line)
                if line.length == 0 { break }
            } while position < NSMaxRange(range)
            let selectionAfter: NSRange
            if selection.length == 0 {
                let firstPrefixLength: Int
                switch command {
                case .heading: firstPrefixLength = 3
                case .headingLevel(let level): firstPrefixLength = level + 1
                case .bulletedList, .quote: firstPrefixLength = 2
                case .numberedList: firstPrefixLength = 3
                case .checklist: firstPrefixLength = 6
                default: return nil
                }
                selectionAfter = NSRange(location: selection.location + firstPrefixLength, length: 0)
            } else {
                selectionAfter = NSRange(location: range.location, length: (replacement as NSString).length)
            }
            return MarkdownEdit(range: range, replacement: replacement, selection: selectionAfter)
        }
    }
}
