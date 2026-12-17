import AppKit
import Foundation

private enum UpdateInstallerError: LocalizedError {
    case invalidReleaseVersion

    var errorDescription: String? {
        switch self {
        case .invalidReleaseVersion:
            return "The selected release version is invalid. Check for updates again."
        }
    }
}

enum UpdateInstaller {
    static func launch(appBundle: URL, version: String) throws {
        guard isReleaseVersion(version) else {
            throw UpdateInstallerError.invalidReleaseVersion
        }
        let helper = appBundle.appendingPathComponent("Contents/Resources/install-update.sh")
        let command = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuickCapture-Update-\(UUID().uuidString).command")
        let script = """
        #!/bin/sh
        exec /bin/sh \(shellQuote(helper.path)) \(shellQuote(appBundle.path)) \
        \(ProcessInfo.processInfo.processIdentifier) \(shellQuote(version)) \(shellQuote(command.path))
        """
        try Data(script.utf8).write(to: command, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", "Terminal", command.path]
        do {
            try process.run()
        } catch {
            try? FileManager.default.removeItem(at: command)
            throw error
        }
    }

    private static func isReleaseVersion(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 && parts.allSatisfy {
            !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber }
        }
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
