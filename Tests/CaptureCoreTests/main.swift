import CaptureCore
import Darwin
import Dispatch
import Foundation

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

func checkFormatting(_ command: MarkdownCommand, text: String, selection: NSRange,
                     expectedText: String, expectedSelection: NSRange) {
    guard let edit = MarkdownFormatting.edit(command, text: text, selection: selection) else {
        check(false, "formatting unexpectedly failed")
        return
    }
    let result = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    check(result == expectedText, "formatting produced unexpected Markdown")
    check(edit.selection == expectedSelection, "formatting produced unexpected selection")
}

checkFormatting(.bold, text: "A 📝 B", selection: NSRange(location: 2, length: 2),
                expectedText: "A **📝** B", expectedSelection: NSRange(location: 4, length: 2))
checkFormatting(.italic, text: "abc", selection: NSRange(location: 1, length: 0),
                expectedText: "a**bc", expectedSelection: NSRange(location: 2, length: 0))
checkFormatting(.heading, text: "one\ntwo", selection: NSRange(location: 5, length: 0),
                expectedText: "one\n## two", expectedSelection: NSRange(location: 8, length: 0))
checkFormatting(.heading, text: "", selection: NSRange(location: 0, length: 0),
                expectedText: "## ", expectedSelection: NSRange(location: 3, length: 0))
checkFormatting(.bulletedList, text: "one\n", selection: NSRange(location: 4, length: 0),
                expectedText: "one\n- ", expectedSelection: NSRange(location: 6, length: 0))
checkFormatting(.bulletedList, text: "one\ntwo\nthree", selection: NSRange(location: 1, length: 7),
                expectedText: "- one\n- two\nthree", expectedSelection: NSRange(location: 0, length: 12))
checkFormatting(.numberedList, text: "one\r\ntwo", selection: NSRange(location: 0, length: 8),
                expectedText: "1. one\r\n2. two", expectedSelection: NSRange(location: 0, length: 14))
checkFormatting(.link, text: "See notes", selection: NSRange(location: 4, length: 5),
                expectedText: "See [notes](url)", expectedSelection: NSRange(location: 12, length: 3))
checkFormatting(.link, text: "", selection: NSRange(location: 0, length: 0),
                expectedText: "[link text](url)", expectedSelection: NSRange(location: 1, length: 9))
check(MarkdownFormatting.edit(.bold, text: "📝", selection: NSRange(location: 1, length: 0)) == nil,
      "formatting must reject selections inside a Unicode character")
check(MarkdownFormatting.edit(.bold, text: "abc", selection: NSRange(location: 4, length: 0)) == nil,
      "formatting must reject out-of-range selections")
checkFormatting(.checklist, text: "one\ntwo", selection: NSRange(location: 1, length: 5),
                expectedText: "- [ ] one\n- [ ] two", expectedSelection: NSRange(location: 0, length: 19))
checkFormatting(.checklist, text: "", selection: NSRange(location: 0, length: 0),
                expectedText: "- [ ] ", expectedSelection: NSRange(location: 6, length: 0))
checkFormatting(.quote, text: "one\r\ntwo", selection: NSRange(location: 0, length: 8),
                expectedText: "> one\r\n> two", expectedSelection: NSRange(location: 0, length: 12))
checkFormatting(.headingLevel(6), text: "📝 title", selection: NSRange(location: 3, length: 0),
                expectedText: "###### 📝 title", expectedSelection: NSRange(location: 10, length: 0))
check(MarkdownFormatting.edit(.headingLevel(7), text: "title", selection: NSRange(location: 0, length: 0)) == nil,
      "invalid heading levels must be rejected")
checkFormatting(.inlineCode, text: "a`b", selection: NSRange(location: 0, length: 3),
                expectedText: "``a`b``", expectedSelection: NSRange(location: 2, length: 3))
checkFormatting(.inlineCode, text: "`x`", selection: NSRange(location: 0, length: 3),
                expectedText: "`` `x` ``", expectedSelection: NSRange(location: 3, length: 3))
checkFormatting(.inlineCode, text: "x", selection: NSRange(location: 1, length: 0),
                expectedText: "x``", expectedSelection: NSRange(location: 2, length: 0))
checkFormatting(.codeBlock, text: "abc", selection: NSRange(location: 1, length: 1),
                expectedText: "a\n```\nb\n```\nc", expectedSelection: NSRange(location: 6, length: 1))
checkFormatting(.codeBlock, text: "a```\nb\n", selection: NSRange(location: 0, length: 7),
                expectedText: "````\na```\nb\n````", expectedSelection: NSRange(location: 5, length: 7))
checkFormatting(.codeBlock, text: "", selection: NSRange(location: 0, length: 0),
                expectedText: "```\n\n```", expectedSelection: NSRange(location: 4, length: 0))

let linkLabel = "A [guide] 📝"
let pastedLink = MarkdownFormatting.linkPaste(text: linkLabel,
                                              selection: NSRange(location: 0, length: linkLabel.utf16.count),
                                              clipboard: " https://example.com/a_(b) \n")
check(pastedLink?.replacement == "[A \\[guide\\] 📝](https://example.com/a_%28b%29)",
      "URL paste must escape label brackets and URL parentheses while preserving Unicode")
check(pastedLink?.selection == NSRange(location: pastedLink!.replacement.utf16.count, length: 0),
      "URL paste must place the caret after the link")
for value in ["plain text", "https://example.com and more", "javascript:alert(1)", "file:///tmp/note.md", "https://"] {
    check(MarkdownFormatting.linkPaste(text: "guide", selection: NSRange(location: 0, length: 5),
                                       clipboard: value) == nil,
          "non-web URLs and ordinary text must use normal paste")
}
check(MarkdownFormatting.linkPaste(text: "guide", selection: NSRange(location: 2, length: 0),
                                   clipboard: "https://example.com") == nil,
      "URL paste without selected text must remain plain paste")
check(MarkdownFormatting.linkPaste(text: "one\ntwo", selection: NSRange(location: 0, length: 7),
                                   clipboard: "https://example.com") == nil,
      "URL paste across lines must remain plain paste")
check(MarkdownFormatting.linkPaste(text: "guide", selection: NSRange(location: 0, length: 6),
                                   clipboard: "https://example.com") == nil,
      "URL paste must reject an invalid selection")

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent(".build/test-inboxes", isDirectory: true)
let fixture = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: fixture) }

let vault = fixture.appendingPathComponent("vault", isDirectory: true)
try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: false)
let inbox = vault.appendingPathComponent("00 - INBOX", isDirectory: true)
let zone = TimeZone(identifier: "America/Los_Angeles")!
let dates = ISO8601DateFormatter()
let firstDate = dates.date(from: "2026-12-09T00:30:00Z")!
let nextDate = dates.date(from: "2026-12-09T09:00:00Z")!
let writer = NoteWriter(inbox: inbox, date: { firstDate }, timeZone: zone)
let text = "First line\nSecond 📝\n"
do {
    _ = try writer.save(" \n ")
    check(false, "whitespace-only captures must fail")
} catch CaptureError.empty {
    // Expected.
}
check(!FileManager.default.fileExists(atPath: inbox.path), "empty capture must not create the inbox")
let first = try writer.save(text)
check(first.path == inbox.appendingPathComponent("2026-12-08/001.md").path,
      "first note must use the local date and 001")
let firstText = try String(contentsOf: first, encoding: .utf8)
check(firstText == "16:30\n\n" + text, "local time must precede the unchanged multiline Unicode draft")
let day = first.deletingLastPathComponent()
let existing = day.appendingPathComponent("003.md")
try "original".write(to: existing, atomically: false, encoding: .utf8)
try "unrelated".write(to: day.appendingPathComponent("notes.md"), atomically: false, encoding: .utf8)
let afterGap = try writer.save("after gap")
check(afterGap.lastPathComponent == "004.md", "numbering must follow the highest existing number, not fill gaps")
let original = try String(contentsOf: existing, encoding: .utf8)
check(original == "original", "existing numbered notes must not be overwritten")
let nextDay = try NoteWriter(inbox: inbox, date: { nextDate }, timeZone: zone).save("next day")
check(nextDay.path == inbox.appendingPathComponent("2026-12-09/001.md").path,
      "each local day must start a separate sequence")
let nextDayText = try String(contentsOf: nextDay, encoding: .utf8)
check(nextDayText == "01:00\n\nnext day", "time and date must use the same local timezone")
let privateParent = fixture.appendingPathComponent("private parent", isDirectory: true)
let grantedInbox = privateParent.appendingPathComponent("selected inbox", isDirectory: true)
try FileManager.default.createDirectory(at: grantedInbox, withIntermediateDirectories: true)
check(chmod(privateParent.path, 0o300) == 0, "test must restrict parent directory reads")
let deniedParent = open(privateParent.path, O_RDONLY | O_DIRECTORY)
let allowedInbox = open(grantedInbox.path, O_RDONLY | O_DIRECTORY)
if deniedParent >= 0 { close(deniedParent) }
if allowedInbox >= 0 { close(allowedInbox) }
var selectedSave: URL?
var selectedError = ""
do {
    selectedSave = try NoteWriter(inbox: grantedInbox, date: { firstDate }, timeZone: zone,
                                  createInboxIfMissing: false).save("selected folder")
} catch { selectedError = error.localizedDescription }
check(chmod(privateParent.path, 0o700) == 0, "test must restore parent permissions")
check(deniedParent < 0 && allowedInbox >= 0, "fixture must deny parent reads but allow inbox access")
check(selectedSave != nil, "chosen inbox must not require reading its parent: \(selectedError)")
var clockReads = 0
let midnightWriter = NoteWriter(inbox: vault.appendingPathComponent("Boundary"), date: {
    clockReads += 1
    return clockReads == 1 ? firstDate : nextDate
}, timeZone: zone)
let midnightNote = try midnightWriter.save("one instant")
let midnightText = try String(contentsOf: midnightNote, encoding: .utf8)
check(clockReads == 1 && midnightNote.deletingLastPathComponent().lastPathComponent == "2026-12-08"
      && midnightText == "16:30\n\none instant",
      "day and time must come from one clock reading across a day boundary")

let group = DispatchGroup()
let gate = DispatchSemaphore(value: 0)
let lock = NSLock()
var results: [URL] = []
var failures: [String] = []
for index in 0..<32 {
    group.enter()
    DispatchQueue.global().async {
        gate.wait()
        do {
            let result = try writer.save("concurrent \(index)")
            lock.lock()
            results.append(result)
            lock.unlock()
        } catch {
            lock.lock()
            failures.append(error.localizedDescription)
            lock.unlock()
        }
        group.leave()
    }
}
for _ in 0..<32 { gate.signal() }
group.wait()
check(failures.isEmpty, "concurrent saves must succeed")
check(results.count == 32 && Set(results).count == 32, "concurrent saves must choose unique names")
let concurrentContents = try results.map { try String(contentsOf: $0, encoding: .utf8) }
check(Set(concurrentContents).count == 32, "concurrent saves must preserve all content")
let expectedNames = Set((5...36).map { String(format: "%03d.md", $0) })
check(Set(results.map(\.lastPathComponent)) == expectedNames, "concurrent collisions must not skip or reuse numbers")
let stillOriginal = try String(contentsOf: existing, encoding: .utf8)
check(stillOriginal == "original", "concurrent saves must preserve existing notes")
try "old high note".write(to: day.appendingPathComponent("999.md"), atomically: false, encoding: .utf8)
let fourDigits = try writer.save("after 999")
check(fourDigits.lastPathComponent == "1000.md", "numbering must grow beyond three digits")

let model = CaptureModel(writer: writer)
var dismissals = 0
model.onSaved = {
    dismissals += 1
    check(model.text.isEmpty, "successful save must clear the draft before dismissal")
    check(FileManager.default.fileExists(atPath: day.appendingPathComponent("1001.md").path),
          "dismissal must happen after the note is saved")
}
model.text = "saved draft"
check(model.save(), "model must report a successful save")
check(dismissals == 1 && !model.isError, "successful save must request dismissal once")
let modelSaved = try String(contentsOf: day.appendingPathComponent("1001.md"), encoding: .utf8)
check(modelSaved == "16:30\n\nsaved draft", "model must save the draft intact after the timestamp")
let imageDate = dates.date(from: "2026-12-13T12:00:00Z")!
let imageWriter = NoteWriter(inbox: inbox, date: { imageDate }, timeZone: zone)
let image = CaptureImage(name: "diagram.png", data: Data([137, 80, 78, 71]), fileExtension: "png")
let imageOnlyNote = try imageWriter.save("", images: [image])
let imageOnlyText = try String(contentsOf: imageOnlyNote, encoding: .utf8)
let imageEmbed = imageOnlyText.components(separatedBy: "\n").last!
check(imageEmbed.hasPrefix("![[") && imageEmbed.hasSuffix("]]"),
      "image-only captures must create an Obsidian embed")
let imageFilename = String(imageEmbed.dropFirst(3).dropLast(2))
let savedImage = imageOnlyNote.deletingLastPathComponent().appendingPathComponent(imageFilename)
let savedImageData = try Data(contentsOf: savedImage)
check(savedImageData == image.data,
      "the embedded image must be saved beside its note without changing its bytes")
let imageModel = CaptureModel(writer: imageWriter)
imageModel.text = "Image with text"
imageModel.addImage(image)
check(imageModel.save(), "captures with text and images must save")
check(imageModel.text.isEmpty && imageModel.images.isEmpty,
      "successful image saves must clear both text and attachments")
let imageModelNote = inbox.appendingPathComponent("2026-12-13/002.md")
let imageModelText = try String(contentsOf: imageModelNote, encoding: .utf8)
check(imageModelText.contains("Image with text\n\n![["), "image embeds must follow the captured text")
var displayCount = 0
var messageAtDisplay = ""
let presentation = CapturePresentation(model: model) {
    displayCount += 1
    messageAtDisplay = model.message
}
presentation.show()
check(displayCount == 1 && messageAtDisplay.isEmpty,
      "reopening after a successful save must not display the old success message")
model.text = "draft in progress"
presentation.show()
check(displayCount == 2 && model.text == "draft in progress",
      "repeated presentation must preserve an in-progress draft")
model.text = " \n "
check(!model.save(), "empty draft must fail")
check(dismissals == 1 && model.isError && model.text == " \n ",
      "empty draft must remain open and unchanged")

let missingVault = fixture.appendingPathComponent("missing-vault", isDirectory: true)
do {
    _ = try NoteWriter(inbox: missingVault.appendingPathComponent("00 - INBOX")).save("draft")
    check(false, "missing vault must fail")
} catch CaptureError.inboxUnavailable {
    // Expected.
}
check(!FileManager.default.fileExists(atPath: missingVault.path), "missing vault must not be created")
let failedModel = CaptureModel(writer: NoteWriter(inbox: missingVault.appendingPathComponent("00 - INBOX")))
var failedDismissals = 0
failedModel.onSaved = { failedDismissals += 1 }
failedModel.text = "unsaved draft"
failedModel.addImage(image)
check(!failedModel.save(), "model must report a failed save")
check(failedDismissals == 0 && failedModel.isError && failedModel.text == "unsaved draft"
      && failedModel.images.count == 1,
      "failed save must retain the text and image attachments and not request dismissal")
check(!failedModel.message.isEmpty, "failed save must expose an error")
let failureMessage = failedModel.message
var failedMessageAtDisplay = ""
let failedPresentation = CapturePresentation(model: failedModel) {
    failedMessageAtDisplay = failedModel.message
}
failedPresentation.show()
check(failedMessageAtDisplay == failureMessage && failedModel.text == "unsaved draft",
      "reopening must preserve a failed save message and draft")

let occupiedInbox = vault.appendingPathComponent("occupied")
try "leave intact".write(to: occupiedInbox, atomically: false, encoding: .utf8)
do {
    _ = try NoteWriter(inbox: occupiedInbox).save("draft")
    check(false, "a file at the inbox path must fail")
} catch CaptureError.inboxUnavailable {
    // Expected.
}
let occupiedText = try String(contentsOf: occupiedInbox, encoding: .utf8)
check(occupiedText == "leave intact", "inbox path file must not be modified")

let outside = fixture.appendingPathComponent("outside", isDirectory: true)
try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
let linkedInbox = vault.appendingPathComponent("linked")
try FileManager.default.createSymbolicLink(at: linkedInbox, withDestinationURL: outside)
do {
    _ = try NoteWriter(inbox: linkedInbox, date: { firstDate }, timeZone: zone).save("draft")
    check(false, "symlinked inbox must fail")
} catch CaptureError.inboxUnavailable {
    // Expected.
}
let outsideContents = try FileManager.default.contentsOfDirectory(atPath: outside.path)
check(outsideContents.isEmpty, "a symlinked inbox must not create files outside the vault")

let occupiedDay = inbox.appendingPathComponent("2026-12-11")
try "leave day intact".write(to: occupiedDay, atomically: false, encoding: .utf8)
let occupiedDate = dates.date(from: "2026-12-11T12:00:00Z")!
do {
    _ = try NoteWriter(inbox: inbox, date: { occupiedDate }, timeZone: zone).save("draft")
    check(false, "a file at the day path must fail")
} catch CaptureError.inboxUnavailable {
    // Expected.
}
let occupiedDayText = try String(contentsOf: occupiedDay, encoding: .utf8)
check(occupiedDayText == "leave day intact", "day path file must not be modified")

let largeDay = inbox.appendingPathComponent("2026-12-12", isDirectory: true)
try FileManager.default.createDirectory(at: largeDay, withIntermediateDirectories: false)
let hugeNote = largeDay.appendingPathComponent("999999999999999999999999999999.md")
try "large".write(to: hugeNote, atomically: false, encoding: .utf8)
let largeDate = dates.date(from: "2026-12-12T12:00:00Z")!
do {
    _ = try NoteWriter(inbox: inbox, date: { largeDate }, timeZone: zone).save("draft")
    check(false, "unrepresentable existing numbers must fail safely")
} catch CaptureError.fileError {
    // Expected.
}
let hugeContents = try String(contentsOf: hugeNote, encoding: .utf8)
check(hugeContents == "large", "unrepresentable numbered note must be preserved")

let restricted = inbox.appendingPathComponent("2026-12-10", isDirectory: true)
try FileManager.default.createDirectory(at: restricted, withIntermediateDirectories: false)
try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: restricted.path)
defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: restricted.path) }
let restrictedDate = dates.date(from: "2026-12-10T12:00:00Z")!
do {
    _ = try NoteWriter(inbox: inbox, date: { restrictedDate }, timeZone: zone).save("draft")
    check(false, "unwritable day folder must fail")
} catch CaptureError.fileError(let detail) {
    check(detail.contains("error"), "permission failure must include the OS error")
}
let restrictedContents = try FileManager.default.contentsOfDirectory(atPath: restricted.path)
check(restrictedContents.isEmpty, "failed creation must not create a note")

let suiteName = "local.capture.tests.\(UUID().uuidString)"
let preferences = UserDefaults(suiteName: suiteName)!
defer { preferences.removePersistentDomain(forName: suiteName) }
let settingsStore = CaptureSettingsStore(storage: preferences, defaultInbox: inbox.path)
let defaults = try settingsStore.load()
check(defaults.inboxPath == inbox.path && defaults.shortcut == .defaultShortcut,
      "fresh settings must use the configured inbox and Ctrl-Option-Space")
let freshSuite = suiteName + ".fresh"
let freshPreferences = UserDefaults(suiteName: freshSuite)!
defer { freshPreferences.removePersistentDomain(forName: freshSuite) }
let sharedStore = CaptureSettingsStore(storage: freshPreferences, defaultInbox: "")
let freshSettings = try sharedStore.load()
check(freshSettings.inboxPath.isEmpty && !freshSettings.createInboxIfMissing,
      "a new installation must require the user to choose an inbox")
do {
    _ = try sharedStore.prepare(freshSettings)
    check(false, "an unset inbox must not be saved")
} catch CaptureSettingsError.invalidDestination {
    // Expected.
}
let legacyData = try JSONEncoder().encode(defaults)
sharedStore.commit(legacyData)
let legacySettings = try sharedStore.load()
check(legacySettings == defaults, "a previously saved default inbox must remain usable")
_ = try sharedStore.prepare(legacySettings)
let coordinator = CaptureSettingsCoordinator(store: settingsStore, current: defaults)
enum TestRegistrationError: Error { case conflict, release }
var registered = Set<UInt32>()
var reject = false
let registration = ShortcutRegistration<UInt32>(
    register: { _, id in
        if reject { throw TestRegistrationError.conflict }
        registered.insert(id)
        return id
    },
    unregister: { id in
        registered.remove(id)
    }
)
try registration.activate(defaults.shortcut)
let selectedInbox = fixture.appendingPathComponent("chosen inbox", isDirectory: true)
try FileManager.default.createDirectory(at: selectedInbox, withIntermediateDirectories: false)
var selected = defaults
selected.inboxPath = selectedInbox.path
selected.createInboxIfMissing = false
selected.shortcut = CaptureShortcut(keyCode: 8, modifiers: CaptureShortcut.control | CaptureShortcut.shift, keyLabel: "C")
try coordinator.apply(selected, activate: registration.activate)
check(coordinator.current == selected && registration.shortcut == selected.shortcut,
      "applying valid settings must activate the selected values")
let reloaded = CaptureSettingsStore(storage: UserDefaults(suiteName: suiteName)!, defaultInbox: inbox.path)
let persisted = try reloaded.load()
check(persisted == selected, "settings must persist across store instances")
check(registered == Set([2]), "a valid shortcut change must release the old shortcut")

let routed = CaptureModel(writerProvider: {
    guard let active = coordinator.current else { throw CaptureSettingsError.noActiveSettings }
    return NoteWriter(inbox: URL(fileURLWithPath: active.inboxPath), date: { firstDate },
                      timeZone: zone, createInboxIfMissing: active.createInboxIfMissing)
})
routed.text = "keep this draft"
var conflict = selected
conflict.shortcut = CaptureShortcut(keyCode: 7, modifiers: CaptureShortcut.control | CaptureShortcut.option, keyLabel: "X")
reject = true
do {
    try coordinator.apply(conflict, activate: registration.activate)
    check(false, "conflicting shortcut must fail")
} catch TestRegistrationError.conflict {
    // Expected.
}
reject = false
let afterConflict = try reloaded.load()
check(coordinator.current == selected && afterConflict == selected && registration.shortcut == selected.shortcut,
      "a conflict must keep the previous active and persisted settings")
check(registered == Set([2]) && routed.text == "keep this draft",
      "a conflict must leave the working shortcut and draft intact")
check(routed.save(), "capture must save after a rejected shortcut")
let routedNote = selectedInbox.appendingPathComponent("2026-12-08/001.md")
let routedText = try String(contentsOf: routedNote, encoding: .utf8)
check(routedText == "16:30\n\nkeep this draft", "capture must use the selected folder itself as inbox")

let bookmark = try selectedInbox.bookmarkData(options: .withSecurityScope,
                                               includingResourceValuesForKeys: nil, relativeTo: nil)
var bookmarked = selected
bookmarked.inboxBookmark = bookmark
let storedBookmark = try reloaded.prepare(bookmarked)
let decodedBookmark = try JSONDecoder().decode(CaptureSettings.self, from: storedBookmark)
check(decodedBookmark == bookmarked, "folder bookmark must persist with the selected settings")
let scopedSuite = suiteName + ".scoped"
let scopedDefaults = UserDefaults(suiteName: scopedSuite)!
defer { scopedDefaults.removePersistentDomain(forName: scopedSuite) }
let scopedStore = CaptureSettingsStore(storage: scopedDefaults, defaultInbox: inbox.path)
scopedStore.commit(storedBookmark)
let restoredScoped = try CaptureSettingsStore(storage: UserDefaults(suiteName: scopedSuite)!,
                                              defaultInbox: inbox.path).load()
check(restoredScoped == bookmarked, "bookmark and destination must survive a settings reload")
let bookmarkedNote = try NoteWriter(inbox: selectedInbox, date: { firstDate }, timeZone: zone,
                                    createInboxIfMissing: false, inboxBookmark: decodedBookmark.inboxBookmark).save("scoped")
let bookmarkedText = try String(contentsOf: bookmarkedNote, encoding: .utf8)
check(bookmarkedText == "16:30\n\nscoped", "a bookmarked destination must accept captures")
let wrongBookmark = try fixture.bookmarkData(options: .withSecurityScope,
                                             includingResourceValuesForKeys: nil, relativeTo: nil)
let mismatchedModel = CaptureModel(writer: NoteWriter(inbox: selectedInbox, date: { firstDate },
    timeZone: zone, createInboxIfMissing: false, inboxBookmark: wrongBookmark))
mismatchedModel.text = "preserve this"
check(!mismatchedModel.save() && mismatchedModel.text == "preserve this" &&
      mismatchedModel.message.contains("different folder"),
      "a bookmark for another folder must fail without changing the draft")
var invalidBookmark = selected
invalidBookmark.inboxBookmark = Data([0, 1, 2])
do {
    _ = try reloaded.prepare(invalidBookmark)
    check(false, "invalid folder bookmarks must not be accepted")
} catch CaptureSettingsError.invalidDestination {
    // Expected.
}

var invalid = selected
invalid.shortcut = CaptureShortcut(keyCode: 0, modifiers: CaptureShortcut.command, keyLabel: "A")
do {
    try coordinator.apply(invalid, activate: registration.activate)
    check(false, "plain Command shortcut must fail validation")
} catch CaptureSettingsError.invalidShortcut {
    // Expected.
}
check(coordinator.current == selected && registered == Set([2]), "invalid shortcuts must not change active settings")

var missing = selected
missing.inboxPath = fixture.appendingPathComponent("missing chosen folder").path
do {
    try coordinator.apply(missing, activate: registration.activate)
    check(false, "missing selected folder must fail validation")
} catch CaptureSettingsError.invalidDestination {
    // Expected.
}
check(coordinator.current == selected && registered == Set([2]), "invalid destinations must not change settings")

var linkedDestination = selected
linkedDestination.inboxPath = linkedInbox.path
do {
    try coordinator.apply(linkedDestination, activate: registration.activate)
    check(false, "symlinked destination must fail validation")
} catch CaptureSettingsError.invalidDestination {
    // Expected.
}
var unwritable = selected
unwritable.inboxPath = restricted.path
do {
    try coordinator.apply(unwritable, activate: registration.activate)
    check(false, "unwritable destination must fail validation")
} catch CaptureSettingsError.invalidDestination {
    // Expected.
}
check(coordinator.current == selected && registered == Set([2]),
      "unsafe or unwritable destinations must not change active settings")

let transient = fixture.appendingPathComponent("transient", isDirectory: true)
try FileManager.default.createDirectory(at: transient, withIntermediateDirectories: false)
var transientSettings = selected
transientSettings.inboxPath = transient.path
try coordinator.apply(transientSettings, activate: registration.activate)
try FileManager.default.removeItem(at: transient)
routed.text = "still unsaved"
check(!routed.save() && routed.text == "still unsaved" && routed.isError,
      "a removed chosen folder must fail while retaining the draft")
check(!FileManager.default.fileExists(atPath: transient.path), "a removed chosen folder must not be recreated")

let isolatedPrefs = UserDefaults(suiteName: suiteName)!
isolatedPrefs.set("wrong type", forKey: "capture.settings.v1")
do {
    _ = try reloaded.load()
    check(false, "invalid saved settings must not silently revert to defaults")
} catch CaptureSettingsError.unreadableSettings {
    // Expected.
}

var rollbackRegistry = Set<UInt32>()
var failOldRelease = false
let rollback = ShortcutRegistration<UInt32>(
    register: { _, id in rollbackRegistry.insert(id); return id },
    unregister: { id in
        if failOldRelease && id == 1 { throw TestRegistrationError.release }
        rollbackRegistry.remove(id)
    }
)
try rollback.activate(defaults.shortcut)
failOldRelease = true
do {
    try rollback.activate(selected.shortcut)
    check(false, "failed old shortcut release must fail")
} catch TestRegistrationError.release {
    // Expected.
}
check(rollback.shortcut == defaults.shortcut && rollbackRegistry == Set([1]),
      "failed replacement must retain the old registration and roll back the new one")
failOldRelease = false
rollback.stop()
registration.stop()
print("CaptureCore checks passed.")
