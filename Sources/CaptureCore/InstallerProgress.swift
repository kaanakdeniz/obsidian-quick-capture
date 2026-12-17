import Foundation

public struct InstallerProgressStep: Equatable {
    public let message: String
    public let fraction: Double
}

/// Maps the verified installer's `==>` stage lines to progress shown in the app.
public enum InstallerProgress {
    private static let stages: [(prefix: String, message: String, fraction: Double)] = [
        ("Downloading", "Downloading update", 0.15),
        ("Verifying release provenance", "Verifying release", 0.4),
        ("Verifying archive checksum", "Checking download", 0.55),
        ("Verifying app signature", "Checking app signature", 0.7),
        ("Installing", "Installing", 0.85),
        ("Installed", "Restarting Quick Capture", 1),
    ]

    public static func step(forOutputLine line: String) -> InstallerProgressStep? {
        guard line.hasPrefix("==> ") else { return nil }
        let text = line.dropFirst(4)
        guard let stage = stages.first(where: { text.hasPrefix($0.prefix) }) else { return nil }
        return InstallerProgressStep(message: stage.message, fraction: stage.fraction)
    }

    public static func failureMessage(fromErrorOutput output: String) -> String {
        let errors = output.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("Error: ") }
        guard let last = errors.last else { return "The update could not be installed." }
        return String(last.dropFirst("Error: ".count))
    }
}
