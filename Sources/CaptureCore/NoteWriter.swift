import Darwin
import Foundation

public enum CaptureError: LocalizedError {
    case empty
    case inboxUnavailable(String)
    case fileError(String)

    public var errorDescription: String? {
        switch self {
        case .empty:
            return "Enter some text before saving."
        case .inboxUnavailable(let details):
            return "Cannot access the inbox: \(details)"
        case .fileError(let message):
            return "Could not save the note: \(message)"
        }
    }
}

public struct NoteWriter {
    public let inbox: URL
    private let date: () -> Date
    private let timeZone: TimeZone?
    private let createInboxIfMissing: Bool
    private let inboxBookmark: Data?

    public init(inbox: URL, date: @escaping () -> Date = Date.init, timeZone: TimeZone? = nil,
                createInboxIfMissing: Bool = true, inboxBookmark: Data? = nil) {
        self.inbox = inbox
        self.date = date
        self.timeZone = timeZone
        self.createInboxIfMissing = createInboxIfMissing
        self.inboxBookmark = inboxBookmark
    }

    private func systemError(_ code: Int32) -> String {
        let message = "\(String(cString: strerror(code))) (error \(code))"
        if code == EPERM || code == EACCES {
            return message + ". Choose the inbox again in Capture Settings or check macOS Privacy & Security permissions"
        }
        return message
    }

    private func openDirectory(_ name: String, in parent: Int32, path: String, create: Bool = true) throws -> Int32 {
        var fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        if fd < 0 && errno == ENOENT && create {
            if mkdirat(parent, name, S_IRWXU) != 0 && errno != EEXIST {
                let code = errno
                throw CaptureError.inboxUnavailable("\(path): \(systemError(code)).")
            }
            fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard fd >= 0 else {
            let code = errno
            throw CaptureError.inboxUnavailable("\(path): \(systemError(code)).")
        }
        return fd
    }

    private func nextNumber(in directory: Int32) throws -> Int {
        let duplicate = dup(directory)
        guard duplicate >= 0 else {
            let code = errno
            throw CaptureError.fileError("Cannot read the day folder: \(systemError(code)).")
        }
        guard let stream = fdopendir(duplicate) else {
            let code = errno
            _ = close(duplicate)
            throw CaptureError.fileError("Cannot read the day folder: \(systemError(code)).")
        }
        defer { closedir(stream) }
        var largest = 0
        while true {
            errno = 0
            guard let entry = readdir(stream) else {
                if errno != 0 {
                    let code = errno
                    throw CaptureError.fileError("Cannot read the day folder: \(systemError(code)).")
                }
                break
            }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) {
                    String(validatingUTF8: $0)
                }
            }
            guard let name else { continue }
            let file = name as NSString
            guard file.pathExtension.lowercased() == "md" else { continue }
            let digits = file.deletingPathExtension
            guard !digits.isEmpty, digits.utf8.allSatisfy({ (48...57).contains($0) }) else { continue }
            guard let number = Int(digits), number < Int.max else {
                throw CaptureError.fileError("A numbered note is too large to choose the next number.")
            }
            largest = max(largest, number)
        }
        return largest + 1
    }

    @discardableResult
    public func save(_ text: String) throws -> URL {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CaptureError.empty
        }
        do {
            return try InboxAccess.withAccess(inbox: inbox, bookmark: inboxBookmark) {
                try saveAccessible(text)
            }
        } catch let error as InboxAccessError {
            throw CaptureError.inboxUnavailable(error.localizedDescription)
        }
    }

    private func saveAccessible(_ text: String) throws -> URL {
        let inboxFD: Int32
        if createInboxIfMissing {
            let vault = inbox.deletingLastPathComponent()
            let vaultFD = open(vault.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            guard vaultFD >= 0 else {
                let code = errno
                throw CaptureError.inboxUnavailable("Vault \(vault.path): \(systemError(code)).")
            }
            defer { close(vaultFD) }
            inboxFD = try openDirectory(inbox.lastPathComponent, in: vaultFD, path: inbox.path)
        } else {
            inboxFD = open(inbox.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            guard inboxFD >= 0 else {
                let code = errno
                throw CaptureError.inboxUnavailable("Inbox \(inbox.path): \(systemError(code)).")
            }
        }
        defer { close(inboxFD) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone ?? .current
        let capturedAt = date()
        formatter.dateFormat = "yyyy-MM-dd"
        let day = formatter.string(from: capturedAt)
        formatter.dateFormat = "HH:mm"
        let time = formatter.string(from: capturedAt)
        let dayURL = inbox.appendingPathComponent(day, isDirectory: true)
        let dayFD = try openDirectory(day, in: inboxFD, path: dayURL.path)
        defer { close(dayFD) }

        var number = try nextNumber(in: dayFD)
        while true {
            let digits = String(number)
            let filename = String(repeating: "0", count: max(0, 3 - digits.count)) + digits + ".md"
            let url = dayURL.appendingPathComponent(filename, isDirectory: false)
            let fd = openat(dayFD, filename, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, S_IRUSR | S_IWUSR)
            if fd < 0 {
                let code = errno
                if code == EEXIST && number < Int.max {
                    number += 1
                    continue
                }
                throw CaptureError.fileError("\(url.path): \(systemError(code)).")
            }

            var failure: Int32?
            let data = Data("\(time)\n\n\(text)".utf8)
            data.withUnsafeBytes { bytes in
                var offset = 0
                while offset < bytes.count {
                    let written = write(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset)
                    if written < 0 {
                        if errno == EINTR { continue }
                        failure = errno
                        break
                    }
                    if written == 0 {
                        failure = EIO
                        break
                    }
                    offset += written
                }
            }
            if close(fd) != 0, failure == nil { failure = errno }
            if let failure {
                throw CaptureError.fileError("\(url.path): \(systemError(failure)). A partial file may remain.")
            }
            return url
        }
    }
}
