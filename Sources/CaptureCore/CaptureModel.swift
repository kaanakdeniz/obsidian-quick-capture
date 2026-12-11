import Combine
import Foundation

public final class CaptureModel: ObservableObject {
    @Published public var text = ""
    @Published public var message = ""
    @Published public var isError = false
    public var onSaved: () -> Void = {}
    private let writerProvider: () throws -> NoteWriter

    public init(writer: NoteWriter) {
        self.writerProvider = { writer }
    }

    public init(writerProvider: @escaping () throws -> NoteWriter) {
        self.writerProvider = writerProvider
    }

    @discardableResult
    public func save() -> Bool {
        do {
            let note = try writerProvider().save(text)
            text = ""
            isError = false
            message = "Saved locally to \(note.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent)."
            onSaved()
            return true
        } catch {
            isError = true
            message = error.localizedDescription
            return false
        }
    }
}
