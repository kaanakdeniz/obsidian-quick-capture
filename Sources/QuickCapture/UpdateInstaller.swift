import AppKit
import CaptureCore
import SwiftUI

/// Runs the bundled, verified installer in the background and reports its stages.
@MainActor
final class UpdateInstallation: ObservableObject {
    enum State: Equatable {
        case running
        case failed(String)
        case finished
    }

    @Published private(set) var state: State = .running
    @Published private(set) var message = "Preparing update"
    @Published private(set) var fraction = 0.05
    let version: String
    private var process: Process?
    private var pendingOutput = ""
    private var errorOutput = ""

    init(version: String) {
        self.version = version
    }

    func start(appBundle: URL, onFinished: @escaping () -> Void) {
        guard ReleaseUpdateChecker.parse(version) != nil else {
            state = .failed("The selected release version is invalid. Check for updates again.")
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [appBundle.appendingPathComponent("Contents/Resources/install.sh").path]
        var environment = ProcessInfo.processInfo.environment
        // Apps launched from Finder don't inherit the shell PATH where Homebrew installs gh.
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        environment["QUICK_CAPTURE_INSTALL_DIR"] = appBundle.deletingLastPathComponent().path
        environment["QUICK_CAPTURE_RELEASE_VERSION"] = version
        environment["QUICK_CAPTURE_UPDATING_PID"] = String(ProcessInfo.processInfo.processIdentifier)
        environment["QUICK_CAPTURE_NO_OPEN"] = "1"
        environment["GH_PROMPT_DISABLED"] = "1"
        process.environment = environment

        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let text = String(decoding: handle.availableData, as: UTF8.self)
            Task { @MainActor in self?.receiveOutput(text) }
        }
        errors.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let text = String(decoding: handle.availableData, as: UTF8.self)
            Task { @MainActor in self?.errorOutput += text }
        }
        process.terminationHandler = { [weak self] process in
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
            let remainingOutput = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let remainingErrors = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let status = process.terminationStatus
            Task { @MainActor in
                guard let self else { return }
                self.receiveOutput(remainingOutput + "\n")
                self.errorOutput += remainingErrors
                self.finish(status: status, onFinished: onFinished)
            }
        }
        do {
            try process.run()
            self.process = process
        } catch {
            state = .failed("Couldn’t start the installer: \(error.localizedDescription)")
        }
    }

    private func receiveOutput(_ text: String) {
        pendingOutput += text
        while let newline = pendingOutput.firstIndex(of: "\n") {
            let line = String(pendingOutput[..<newline])
            pendingOutput.removeSubrange(...newline)
            if let step = InstallerProgress.step(forOutputLine: line), step.fraction >= fraction {
                message = step.message
                fraction = step.fraction
            }
        }
    }

    private func finish(status: Int32, onFinished: () -> Void) {
        process = nil
        guard status == 0 else {
            state = .failed(InstallerProgress.failureMessage(fromErrorOutput: errorOutput))
            return
        }
        message = "Restarting Quick Capture"
        fraction = 1
        state = .finished
        onFinished()
    }
}

struct UpdateProgressView: View {
    @ObservedObject var installation: UpdateInstallation
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isFailed ? "Update failed" : "Updating Quick Capture")
                .font(.system(size: 15, weight: .medium))
            ProgressView(value: installation.fraction)
                .tint(isFailed ? .red : CaptureStyle.accent)
            if case .failed(let message) = installation.state {
                Text("\(message) Quick Capture \(currentVersion) is unchanged.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Close", action: close).keyboardShortcut(.defaultAction)
                }
            } else {
                Text("\(installation.message) · Version \(installation.version)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(20)
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var isFailed: Bool {
        if case .failed = installation.state { return true }
        return false
    }

    private var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
