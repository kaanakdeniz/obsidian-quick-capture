import AppKit
import CaptureCore
import SwiftUI

@MainActor
final class UpdateCheckModel: ObservableObject {
    enum State {
        case notChecked
        case checking
        case upToDate
        case available(version: String, url: URL)
        case failed(String)
    }

    @Published private(set) var state: State
    @Published private(set) var lastCheckedAt: Date?
    @Published var automaticChecks: Bool {
        didSet {
            defaults.set(automaticChecks, forKey: Key.automaticChecks)
            if started { applyAutomaticChecks() }
        }
    }
    private var isChecking = false
    private let checker: ReleaseUpdateChecker
    private let defaults: UserDefaults
    private let now: () -> Date
    private let appVersion: String?
    private var dailyTimer: Timer?
    private var started = false

    private enum Key {
        static let lastCheckedAt = "releaseUpdates.lastCheckedAt"
        static let checkedVersion = "releaseUpdates.checkedVersion"
        static let availableVersion = "releaseUpdates.availableVersion"
        static let result = "releaseUpdates.result"
        static let failureMessage = "releaseUpdates.failureMessage"
        static let automaticChecks = "releaseUpdates.automaticChecks"
    }

    init(defaults: UserDefaults = .standard, checker: ReleaseUpdateChecker = ReleaseUpdateChecker(),
         appVersion: String? = nil, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.checker = checker
        self.now = now
        self.appVersion = appVersion
        self.automaticChecks = defaults.object(forKey: Key.automaticChecks) as? Bool ?? true

        let currentVersion = appVersion
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let checkedVersion = defaults.string(forKey: Key.checkedVersion)
        if currentVersion == checkedVersion {
            let savedCheckDate = defaults.object(forKey: Key.lastCheckedAt) as? Date
            switch defaults.string(forKey: Key.result) {
            case "available":
                if let version = defaults.string(forKey: Key.availableVersion), let savedCheckDate {
                    lastCheckedAt = savedCheckDate
                    state = .available(version: version, url: ReleaseUpdateChecker.releaseURL)
                } else {
                    defaults.removeObject(forKey: Key.lastCheckedAt)
                    lastCheckedAt = nil
                    state = .notChecked
                }
            case "upToDate" where savedCheckDate != nil:
                lastCheckedAt = savedCheckDate
                state = .upToDate
            case "failed" where savedCheckDate != nil:
                lastCheckedAt = savedCheckDate
                state = .failed(defaults.string(forKey: Key.failureMessage) ?? "The previous update check failed.")
            default:
                defaults.removeObject(forKey: Key.lastCheckedAt)
                lastCheckedAt = nil
                state = .notChecked
            }
        } else {
            defaults.removeObject(forKey: Key.lastCheckedAt)
            defaults.removeObject(forKey: Key.checkedVersion)
            defaults.removeObject(forKey: Key.availableVersion)
            defaults.removeObject(forKey: Key.result)
            defaults.removeObject(forKey: Key.failureMessage)
            lastCheckedAt = nil
            state = .notChecked
        }
    }

    func startDailyChecks() {
        guard !started else { return }
        started = true
        applyAutomaticChecks()
    }

    private func applyAutomaticChecks() {
        guard automaticChecks else {
            dailyTimer?.invalidate()
            dailyTimer = nil
            return
        }
        guard !isChecking else { return }
        if ReleaseUpdateSchedule.isDue(lastCheckedAt: lastCheckedAt, now: now()) {
            check()
        } else {
            scheduleNextCheck()
        }
    }

    func check() {
        guard !isChecking else { return }
        dailyTimer?.invalidate()
        dailyTimer = nil
        guard let version = appVersion
                ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            state = .failed("The installed app’s version is missing. Reinstall Quick Capture from its official release.")
            return
        }
        isChecking = true
        state = .checking
        Task {
            do {
                switch try await checker.check(currentVersion: version) {
                case .upToDate: state = .upToDate
                case .available(let version, let url): state = .available(version: version, url: url)
                }
            } catch {
                state = .failed(error.localizedDescription)
            }
            lastCheckedAt = now()
            defaults.set(lastCheckedAt, forKey: Key.lastCheckedAt)
            defaults.set(version, forKey: Key.checkedVersion)
            switch state {
            case .available(let version, _):
                defaults.set("available", forKey: Key.result)
                defaults.set(version, forKey: Key.availableVersion)
                defaults.removeObject(forKey: Key.failureMessage)
            case .upToDate:
                defaults.set("upToDate", forKey: Key.result)
                defaults.removeObject(forKey: Key.availableVersion)
                defaults.removeObject(forKey: Key.failureMessage)
            case .failed(let message):
                defaults.set("failed", forKey: Key.result)
                defaults.set(message, forKey: Key.failureMessage)
                defaults.removeObject(forKey: Key.availableVersion)
            case .notChecked, .checking:
                break
            }
            isChecking = false
            scheduleNextCheck()
        }
    }

    func installAvailableUpdate(_ install: (String) -> Void) {
        guard case .available(let version, _) = state else { return }
        install(version)
    }

    func canInstall(hasUnsavedCapture: Bool) -> Bool {
        guard case .available = state else { return false }
        return !hasUnsavedCapture
    }

    private func scheduleNextCheck() {
        guard started, automaticChecks else { return }
        dailyTimer?.invalidate()
        let delay = ReleaseUpdateSchedule.delayUntilNextCheck(lastCheckedAt: lastCheckedAt, now: now())
        dailyTimer = Timer.scheduledTimer(withTimeInterval: max(delay, 1), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
    }

    func openRelease(_ url: URL) {
        if !NSWorkspace.shared.open(url) {
            state = .failed("Could not open the release page. Visit \(url.absoluteString) in your browser.")
        }
    }
}

struct UpdateCheckView: View {
    @ObservedObject var model: UpdateCheckModel
    @ObservedObject var capture: CaptureModel
    let close: () -> Void
    let installUpdate: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 24))
                    .foregroundStyle(.secondary)
                    .frame(width: 48, height: 48)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 12) {
                    switch model.state {
                    case .notChecked:
                        if model.automaticChecks {
                            heading("Updates are checked daily", detail: "Quick Capture checks in the background while it’s running.")
                        } else {
                            heading("Automatic checks are off", detail: "Check now, or turn on automatic checks in Settings.")
                        }
                    case .checking:
                        heading("Checking for updates", detail: "Looking for the latest Quick Capture release on GitHub.")
                        ProgressView().controlSize(.small)
                    case .upToDate:
                        heading("You’re up to date", detail: "You’re running the latest release of Quick Capture or a newer build.")
                    case .available(let version, _):
                        heading("An update is available", detail: "Quick Capture \(version) is ready to download.")
                        Text("Save any drafts first. Quick Capture downloads and verifies the update in the background, then restarts.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    case .failed(let message):
                        heading("Couldn’t check for updates", detail: message)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                Spacer()
                switch model.state {
                case .notChecked:
                    Button("Check Now") { model.check() }
                case .checking:
                    Button("Close", action: close)
                case .upToDate:
                    Button("Done", action: close).keyboardShortcut(.defaultAction)
                case .available(_, let url):
                    Button("Not now", action: close)
                    Button("View release") { model.openRelease(url) }
                    Button("Install Update") { model.installAvailableUpdate(installUpdate) }
                        .buttonStyle(.borderedProminent)
                        .tint(CaptureStyle.accent)
                        .disabled(!model.canInstall(hasUnsavedCapture: hasUnsavedCapture))
                case .failed:
                    Button("Close", action: close)
                    Button("Try again") { model.check() }
                        .buttonStyle(.borderedProminent)
                        .tint(CaptureStyle.accent)
                }
            }
        }
        .padding(24)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func heading(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 20, weight: .medium))
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var hasUnsavedCapture: Bool {
        !capture.text.isEmpty || !capture.images.isEmpty
    }
}
