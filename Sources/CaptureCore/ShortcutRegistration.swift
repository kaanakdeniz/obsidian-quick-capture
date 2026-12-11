import Foundation

public final class ShortcutRegistration<Token> {
    public private(set) var shortcut: CaptureShortcut?
    public private(set) var identifier: UInt32 = 0
    private var token: Token?
    private let register: (CaptureShortcut, UInt32) throws -> Token
    private let unregister: (Token) throws -> Void

    public init(register: @escaping (CaptureShortcut, UInt32) throws -> Token,
                unregister: @escaping (Token) throws -> Void) {
        self.register = register
        self.unregister = unregister
    }

    public func activate(_ candidate: CaptureShortcut) throws {
        try candidate.validate()
        if let shortcut, shortcut.keyCode == candidate.keyCode,
           shortcut.modifiers == candidate.modifiers, token != nil {
            self.shortcut = candidate
            return
        }
        var newID = identifier &+ 1
        if newID == 0 { newID = 1 }
        let replacement = try register(candidate, newID)
        if let token {
            do {
                try unregister(token)
            } catch {
                try? unregister(replacement)
                throw error
            }
        }
        token = replacement
        identifier = newID
        shortcut = candidate
    }

    public func stop() {
        if let token { try? unregister(token) }
        token = nil
        shortcut = nil
    }
}
