import AppKit
import CaptureCore
import SwiftUI
import UniformTypeIdentifiers

struct CaptureView: View {
    @ObservedObject var model: CaptureModel
    @ObservedObject var settings: CaptureSettingsCoordinator
    let openSettings: () -> Void
    @StateObject private var editor = MarkdownEditorController()

    private var inboxPath: String { settings.current?.inboxPath ?? "" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .frame(width: 28, height: 28)
                    .foregroundStyle(.secondary)
                if inboxPath.isEmpty {
                    Button("Choose an inbox…", action: openSettings)
                        .buttonStyle(.link)
                } else {
                    Text(URL(fileURLWithPath: inboxPath).lastPathComponent)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(inboxPath)
                        .accessibilityLabel("Inbox folder: \(inboxPath)")
                    Text("/").foregroundStyle(.tertiary)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(context.date, format: .dateTime.day().month(.abbreviated).year())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text("Markdown")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Button(action: openSettings) {
                    Image(systemName: "gearshape").frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless)
                .help("Settings")
                .accessibilityLabel("Settings")
            }
            .font(.system(size: 12))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()
            formattingToolbar
            Divider()

            MarkdownEditor(text: $model.text, controller: editor) { model.addImage($0) }
                .frame(minHeight: 180)

            if !model.images.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(model.images) { image in
                            HStack(spacing: 8) {
                                Image(systemName: "photo").foregroundStyle(.secondary)
                                Text(image.name).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                                Button {
                                    model.removeImage(id: image.id)
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .buttonStyle(.borderless)
                                .help("Remove image")
                                .accessibilityLabel("Remove \(image.name)")
                            }
                            .font(.system(size: 12))
                            .padding(8)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
                }
                .frame(maxHeight: 100)
                .background(Color(nsColor: .textBackgroundColor))
            }

            Divider()
            HStack(spacing: 16) {
                if !footerMessage.isEmpty {
                    Text(footerMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(model.isError ? Color.red : Color.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("capture-status")
                }
                Spacer(minLength: 0)
                Button {
                    if !model.save() { editor.focus() }
                } label: {
                    HStack(spacing: 12) {
                        Text("Save to Inbox")
                        Text("⌘↵").opacity(0.75)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(CaptureStyle.accent)
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(inboxPath.isEmpty)
            }
            .padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 540, minHeight: 340)
        .onAppear { DispatchQueue.main.async { editor.focus() } }
        .onReceive(NotificationCenter.default.publisher(for: .captureFocus)) { _ in
            editor.focus()
        }
    }

    private var footerMessage: String {
        if !model.message.isEmpty { return model.message }
        return inboxPath.isEmpty ? "Choose an inbox before saving" : ""
    }

    private var formattingToolbar: some View {
        HStack(spacing: 4) {
            formatButton("Bold", systemImage: "bold", command: .bold)
            formatButton("Italic", systemImage: "italic", command: .italic)
            toolbarDivider
            Button("H2") { editor.apply(.heading) }
                .frame(width: 28, height: 28)
                .help(MarkdownShortcut.help("Heading 2", command: .heading))
                .accessibilityLabel("Heading 2")
            Menu {
                ForEach(1...6, id: \.self) { level in
                    Button(MarkdownShortcut.help("Heading \(level)", command: .headingLevel(level))) {
                        editor.apply(.headingLevel(level))
                    }
                }
            } label: {
                Text("H")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 32, height: 28)
            .help("More heading levels")
            .accessibilityLabel("More heading levels")
            toolbarDivider
            formatButton("Bulleted list", systemImage: "list.bullet", command: .bulletedList)
            formatButton("Numbered list", systemImage: "list.number", command: .numberedList)
            formatButton("Checklist", systemImage: "checklist", command: .checklist)
            toolbarDivider
            formatButton("Quote", systemImage: "text.quote", command: .quote)
            formatButton("Inline code", systemImage: "chevron.left.forwardslash.chevron.right", command: .inlineCode)
            formatButton("Code block", systemImage: "curlybraces", command: .codeBlock)
            formatButton("Link", systemImage: "link", command: .link)
            Spacer(minLength: 0)
            Button(action: addImages) {
                Image(systemName: "photo").frame(width: 28, height: 28)
            }
            .help("Add images")
            .accessibilityLabel("Add images")
        }
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .buttonStyle(.borderless)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var toolbarDivider: some View {
        Divider().frame(height: 16).padding(.horizontal, 4)
    }

    private func formatButton(_ title: String, systemImage: String, command: MarkdownCommand) -> some View {
        Button { editor.apply(command) } label: {
            Image(systemName: systemImage).frame(width: 28, height: 28)
        }
        .help(MarkdownShortcut.help(title, command: command))
        .accessibilityLabel(title)
    }

    private func addImages() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }

        for url in panel.urls {
            let fileExtension = url.pathExtension.lowercased()
            guard CaptureImage.supportsFileExtension(fileExtension),
                  let type = UTType(filenameExtension: fileExtension),
                  type.conforms(to: .image) else {
                model.isError = true
                model.message = "Unsupported image format: \(url.lastPathComponent)."
                continue
            }
            do {
                let data = try Data(contentsOf: url)
                guard NSImage(data: data) != nil else {
                    model.isError = true
                    model.message = "Could not read image: \(url.lastPathComponent)."
                    continue
                }
                model.addImage(CaptureImage(name: url.lastPathComponent, data: data,
                                            fileExtension: fileExtension))
            } catch {
                model.isError = true
                model.message = "Could not read image \(url.lastPathComponent): \(error.localizedDescription)"
            }
        }
    }
}
