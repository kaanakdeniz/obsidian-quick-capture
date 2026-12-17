import AppKit
import CaptureCore
import SwiftUI

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

final class StubProtocol: URLProtocol {
    static var requests = 0
    static var shouldFail = false
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests += 1
        if Self.shouldFail {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let body = Data(#"{"tag_name":"v1.2.0","draft":false,"prerelease":false}"#.utf8)
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor func runChecks() {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let suite = "UpdateViewChecks-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubProtocol.self]
    let checker = ReleaseUpdateChecker(session: URLSession(configuration: configuration))
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let updates = UpdateCheckModel(defaults: defaults, checker: checker, appVersion: "1.1.1", now: { now })

    check(StubProtocol.requests == 0, "constructing update settings makes no request")
    check(ReleaseUpdateSchedule.isDue(lastCheckedAt: nil, now: now), "first daily check is due")
    updates.startDailyChecks()
    let deadline = Date().addingTimeInterval(5)
    while StubProtocol.requests == 0 && Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    while Date() < deadline {
        if case .available = updates.state { break }
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    guard case .available(let version, _) = updates.state else {
        check(false, "daily release check displays the available version")
        return
    }
    check(version == "1.2.0", "the available release version is displayed")
    check(updates.canInstall(hasUnsavedCapture: false), "install is available when there is no draft")
    check(!updates.canInstall(hasUnsavedCapture: true), "install is disabled while a draft is unsaved")
    var installedVersion: String?
    updates.installAvailableUpdate { installedVersion = $0 }
    check(installedVersion == "1.2.0", "Install Update uses the checked release version")

    let restored = UpdateCheckModel(defaults: defaults, checker: checker, appVersion: "1.1.1", now: { now })
    if case .available(let cachedVersion, _) = restored.state {
        check(cachedVersion == "1.2.0", "the available release remains visible after relaunch")
    } else {
        check(false, "the available release is restored from settings")
    }
    restored.startDailyChecks()
    check(StubProtocol.requests == 1, "an update check less than 24 hours ago is not repeated")

    let capture = CaptureModel(writerProvider: { throw CocoaError(.fileNoSuchFile) })
    var installCallbackCount = 0
    let settings = SettingsView(settings: .defaults(inboxPath: "/Example/Inbox"),
                                updates: updates, capture: capture,
                                installUpdate: { version in
                                    installCallbackCount += 1
                                    check(version == "1.2.0", "the install action uses the checked release")
                                },
                                apply: { _ in })
    check(settings.updateButtonTitle == "Install Update", "Settings exposes Install Update when a release is available")
    check(!settings.updateButtonDisabled, "Settings enables installation when no capture is unsaved")
    settings.updateAction()
    check(installCallbackCount == 1, "Settings invokes the installer for the available release")
    capture.text = "draft"
    check(settings.updateButtonDisabled, "Settings disables installation while a draft is unsaved")
    settings.updateAction()
    check(installCallbackCount == 1, "Settings does not invoke installation while a draft is unsaved")
    capture.text = ""

    let host = NSHostingView(rootView: settings)
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 400),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = host
    host.appearance = NSAppearance(named: .darkAqua)
    window.setContentSize(host.fittingSize)
    window.makeKeyAndOrderFront(nil)
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))

    window.orderOut(nil)

    StubProtocol.shouldFail = true
    updates.check()
    let failureDeadline = Date().addingTimeInterval(5)
    while Date() < failureDeadline {
        if case .failed = updates.state { break }
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    guard case .failed = updates.state else {
        check(false, "a failed manual check is reported")
        return
    }
    let afterFailure = UpdateCheckModel(defaults: defaults, checker: checker, appVersion: "1.1.1", now: { now })
    if case .failed = afterFailure.state {
        check(true, "the failed result remains visible after relaunch")
    } else {
        check(false, "the failed result remains visible after relaunch")
    }
    afterFailure.startDailyChecks()
    check(StubProtocol.requests == 2, "a recent failed check is not retried before 24 hours")

    StubProtocol.shouldFail = false
    let manualSuite = "UpdateViewChecks-manual-\(UUID().uuidString)"
    let manualDefaults = UserDefaults(suiteName: manualSuite)!
    manualDefaults.removePersistentDomain(forName: manualSuite)
    let manual = UpdateCheckModel(defaults: manualDefaults, checker: checker, appVersion: "1.1.1", now: { now })
    check(manual.automaticChecks, "automatic checks are on by default")
    manual.automaticChecks = false
    manual.startDailyChecks()
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    check(StubProtocol.requests == 2, "no check runs at launch when automatic checks are off")
    let manualRestored = UpdateCheckModel(defaults: manualDefaults, checker: checker, appVersion: "1.1.1", now: { now })
    check(!manualRestored.automaticChecks, "turning off automatic checks persists across launches")
    manual.automaticChecks = true
    let enableDeadline = Date().addingTimeInterval(5)
    while StubProtocol.requests == 2 && Date() < enableDeadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    check(StubProtocol.requests == 3, "turning automatic checks back on runs an overdue check")
    manualDefaults.removePersistentDomain(forName: manualSuite)

    print("UpdateViewChecks passed")
    exit(0)
}

MainActor.assumeIsolated { runChecks() }
