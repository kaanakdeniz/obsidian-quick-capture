import Foundation

public enum InboxAccessError: LocalizedError {
    case invalidBookmark
    case staleOrMoved

    public var errorDescription: String? {
        switch self {
        case .invalidBookmark:
            return "The saved folder permission is unavailable. Choose the inbox again in Settings."
        case .staleOrMoved:
            return "The saved folder permission is stale or points to a different folder. Choose the inbox again in Settings."
        }
    }
}

public enum InboxAccess {
    public static func withAccess<T>(inbox: URL, bookmark: Data?, perform: () throws -> T) throws -> T {
        guard let bookmark else { return try perform() }
        var stale = false
        let resolved: URL
        do {
            resolved = try URL(resolvingBookmarkData: bookmark, options: .withSecurityScope,
                               relativeTo: nil, bookmarkDataIsStale: &stale)
        } catch {
            throw InboxAccessError.invalidBookmark
        }
        guard !stale, resolved.standardizedFileURL.path == inbox.standardizedFileURL.path else {
            throw InboxAccessError.staleOrMoved
        }
        let active = resolved.startAccessingSecurityScopedResource()
        defer { if active { resolved.stopAccessingSecurityScopedResource() } }
        return try perform()
    }
}
