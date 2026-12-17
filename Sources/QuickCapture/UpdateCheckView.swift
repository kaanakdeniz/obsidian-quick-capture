import AppKit
import CaptureCore
import SwiftUI

@MainActor
final class UpdateCheckModel: ObservableObject {
    enum State {
        case checking
        case upToDate
        case available(version: String, url: URL)
        case failed(String)
    }

    @Published private(set) var state: State = .checking
    private var isChecking = false
    private let checker = ReleaseUpdateChecker()

    func check() {
        guard !isChecking else { return }
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            state = .failed("The installed app’s version is missing. Reinstall Quick Capture from its official release.")
            return
        }
        isChecking = true
        state = .checking
        Task {
            defer { isChecking = false }
            do {
                switch try await checker.check(currentVersion: version) {
                case .upToDate: state = .upToDate
                case .available(let version, let url): state = .available(version: version, url: url)
                }
            } catch {
                state = .failed(error.localizedDescription)
            }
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
    let close: () -> Void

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
                    case .checking:
                        heading("Checking for updates", detail: "Looking for the latest Quick Capture release on GitHub.")
                        ProgressView().controlSize(.small)
                    case .upToDate:
                        heading("You’re up to date", detail: "You’re running the latest release of Quick Capture or a newer build.")
                    case .available(let version, _):
                        heading("An update is available", detail: "Quick Capture \(version) is ready to download.")
                        Text("View the official release, save any drafts, then quit the app before installing. Your settings are kept.")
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
                case .checking:
                    Button("Close", action: close)
                case .upToDate:
                    Button("Done", action: close).keyboardShortcut(.defaultAction)
                case .available(_, let url):
                    Button("Not now", action: close)
                    Button("View release on GitHub") { model.openRelease(url) }
                        .buttonStyle(.borderedProminent)
                        .tint(CaptureStyle.accent)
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
}
