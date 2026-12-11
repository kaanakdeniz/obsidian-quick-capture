import Darwin
import Foundation

public struct CaptureShortcut: Codable, Equatable {
    public static let control: UInt32 = 1
    public static let option: UInt32 = 2
    public static let shift: UInt32 = 4
    public static let command: UInt32 = 8
    public var keyCode: UInt32
    public var modifiers: UInt32
    public var keyLabel: String

    public static let defaultShortcut = CaptureShortcut(keyCode: 49, modifiers: control | option, keyLabel: "Space")

    public init(keyCode: UInt32, modifiers: UInt32, keyLabel: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyLabel = keyLabel
    }

    public var description: String {
        var result = ""
        if modifiers & Self.control != 0 { result += "⌃" }
        if modifiers & Self.option != 0 { result += "⌥" }
        if modifiers & Self.shift != 0 { result += "⇧" }
        if modifiers & Self.command != 0 { result += "⌘" }
        return result + keyLabel
    }

    public func validate() throws {
        let all = Self.control | Self.option | Self.shift | Self.command
        let reservedCodes: Set<UInt32> = [36, 48, 51, 53, 55, 56, 57, 58, 59, 60, 61, 62, 63, 76, 117]
        guard keyCode <= 127, !reservedCodes.contains(keyCode),
              modifiers & ~all == 0, modifiers & (Self.control | Self.option | Self.command) != 0,
              modifiers != Self.command,
              !keyLabel.isEmpty, keyLabel.count <= 8,
              keyLabel.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw CaptureSettingsError.invalidShortcut
        }
    }
}

public struct CaptureSettings: Codable, Equatable {
    public var inboxPath: String
    public var createInboxIfMissing: Bool
    public var shortcut: CaptureShortcut
    public var inboxBookmark: Data? = nil

    public static func defaults(inboxPath: String) -> CaptureSettings {
        CaptureSettings(inboxPath: inboxPath, createInboxIfMissing: !inboxPath.isEmpty, shortcut: .defaultShortcut)
    }
}

public enum CaptureSettingsError: LocalizedError {
    case invalidShortcut
    case invalidDestination(String)
    case unreadableSettings
    case noActiveSettings

    public var errorDescription: String? {
        switch self {
        case .invalidShortcut:
            return "Choose a regular key with Control, Option, or Command. Command without another modifier, Return, Tab, Escape, and Delete are not allowed."
        case .invalidDestination(let details):
            return "Cannot use this inbox: \(details)"
        case .unreadableSettings:
            return "Saved settings are invalid. Open Settings and explicitly choose a destination and shortcut."
        case .noActiveSettings:
            return "Capture settings are unavailable. Open Settings before saving."
        }
    }
}

public protocol CaptureSettingsStorage {
    func data(forKey key: String) -> Data?
    func object(forKey key: String) -> Any?
    func set(_ value: Data, forKey key: String)
}

extension UserDefaults: CaptureSettingsStorage {
    public func set(_ value: Data, forKey key: String) { set(value as Any, forKey: key) }
}

public final class CaptureSettingsStore {
    private let storage: CaptureSettingsStorage
    private let defaultInbox: String
    private let key = "capture.settings.v1"

    public init(storage: CaptureSettingsStorage, defaultInbox: String) {
        self.storage = storage
        self.defaultInbox = defaultInbox
    }

    private func validateStructure(_ settings: CaptureSettings) throws {
        try settings.shortcut.validate()
        guard settings.inboxPath.hasPrefix("/"),
              URL(fileURLWithPath: settings.inboxPath).standardizedFileURL.path == settings.inboxPath,
              !settings.createInboxIfMissing || settings.inboxPath == defaultInbox ||
                  URL(fileURLWithPath: settings.inboxPath).lastPathComponent == "00 - INBOX" else {
            throw CaptureSettingsError.invalidDestination("Choose an absolute folder path.")
        }
    }

    public func load() throws -> CaptureSettings {
        guard let data = storage.data(forKey: key) else {
            if storage.object(forKey: key) != nil { throw CaptureSettingsError.unreadableSettings }
            return .defaults(inboxPath: defaultInbox)
        }
        do {
            let settings = try JSONDecoder().decode(CaptureSettings.self, from: data)
            try validateStructure(settings)
            return settings
        } catch {
            throw CaptureSettingsError.unreadableSettings
        }
    }

    public func prepare(_ settings: CaptureSettings) throws -> Data {
        try validateStructure(settings)
        try validateFolder(settings)
        return try JSONEncoder().encode(settings)
    }

    public func commit(_ data: Data) {
        storage.set(data, forKey: key)
    }

    private func validateFolder(_ settings: CaptureSettings) throws {
        do {
            try InboxAccess.withAccess(inbox: URL(fileURLWithPath: settings.inboxPath),
                                       bookmark: settings.inboxBookmark) {
                try validateAccessibleFolder(settings)
            }
        } catch let error as InboxAccessError {
            throw CaptureSettingsError.invalidDestination(error.localizedDescription)
        }
    }

    private func validateAccessibleFolder(_ settings: CaptureSettings) throws {
        var path = settings.inboxPath
        var fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        if fd < 0 && errno == ENOENT && settings.createInboxIfMissing {
            path = URL(fileURLWithPath: path).deletingLastPathComponent().path
            fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        }
        guard fd >= 0 else {
            let code = errno
            throw CaptureSettingsError.invalidDestination("\(path): \(String(cString: strerror(code))) (error \(code)).")
        }
        defer { close(fd) }
        guard faccessat(fd, ".", W_OK | X_OK, 0) == 0 else {
            let code = errno
            throw CaptureSettingsError.invalidDestination("\(path): \(String(cString: strerror(code))) (error \(code)).")
        }
    }
}
