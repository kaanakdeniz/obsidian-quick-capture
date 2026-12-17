import CaptureCore
import Foundation

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

final class StubProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, Data))?
    static var lastRequest: URLRequest?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        StubProtocol.lastRequest = request
        do {
            let (status, data) = try StubProtocol.handler!(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}

let configuration = URLSessionConfiguration.ephemeral
configuration.protocolClasses = [StubProtocol.self]
let checker = ReleaseUpdateChecker(session: URLSession(configuration: configuration))

func release(_ tag: String, draft: Bool = false, prerelease: Bool = false) -> Data {
    Data("{\"tag_name\":\"\(tag)\",\"draft\":\(draft),\"prerelease\":\(prerelease),\"html_url\":\"https://evil.example/x\"}".utf8)
}

func run(current: String, status: Int = 200, body: Data) async -> Result<ReleaseUpdateResult, Error> {
    StubProtocol.handler = { _ in (status, body) }
    do { return .success(try await checker.check(currentVersion: current)) }
    catch { return .failure(error) }
}

func expectError(_ result: Result<ReleaseUpdateResult, Error>, _ expected: ReleaseUpdateError, _ message: String) {
    if case .failure(let error) = result, let e = error as? ReleaseUpdateError {
        check(e == expected, message)
        check(e.errorDescription?.isEmpty == false, "\(message): localized description")
    } else {
        check(false, message)
    }
}

let trusted = URL(string: "https://github.com/kaanakdeniz/obsidian-quick-capture/releases/latest")!

let task = Task {
    let stages = [
        "==> Downloading Quick Capture v1.2.0",
        "==> Verifying release provenance",
        "==> Verifying archive checksum",
        "==> Verifying app signature and version",
        "==> Installing Quick Capture",
        "==> Installed /Users/example/Applications/Quick Capture.app",
    ].compactMap(InstallerProgress.step(forOutputLine:))
    check(stages.count == 6, "every installer stage advances the progress bar")
    check(zip(stages, stages.dropFirst()).allSatisfy { $0.fraction < $1.fraction },
          "installer progress only moves forward")
    check(stages.last?.fraction == 1, "a completed install fills the progress bar")
    check(InstallerProgress.step(forOutputLine: "Error: Download failed.") == nil,
          "errors are not progress stages")
    check(InstallerProgress.failureMessage(fromErrorOutput: "noise\nError: Checksum verification failed.\n")
          == "Checksum verification failed.", "the installer error is shown to the user")
    check(InstallerProgress.failureMessage(fromErrorOutput: "") == "The update could not be installed.",
          "a silent failure still explains itself")

    let now = Date(timeIntervalSince1970: 1_800_000_000)
    check(ReleaseUpdateSchedule.isDue(lastCheckedAt: nil, now: now),
          "the first background check is due immediately")
    check(!ReleaseUpdateSchedule.isDue(lastCheckedAt: now.addingTimeInterval(-86_399), now: now),
          "a completed check less than 24 hours ago is not due")
    check(ReleaseUpdateSchedule.isDue(lastCheckedAt: now.addingTimeInterval(-86_400), now: now),
          "a check becomes due after 24 hours")
    check(!ReleaseUpdateSchedule.isDue(lastCheckedAt: now.addingTimeInterval(60), now: now),
          "a future check timestamp is not due")

    let newer = await run(current: "1.0.9", body: release("v1.0.10"))
    check((try? newer.get()) == .available(version: "1.0.10", url: trusted),
          "1.0.9 must update to 1.0.10 with the trusted URL, not html_url")
    let req = StubProtocol.lastRequest!
    check(req.httpMethod == "GET", "must GET")
    check(req.url?.absoluteString == "https://api.github.com/repos/kaanakdeniz/obsidian-quick-capture/releases/latest", "fixed API URL")
    check(req.value(forHTTPHeaderField: "Authorization") == nil, "no auth header")
    check(req.value(forHTTPHeaderField: "Accept") != nil && req.value(forHTTPHeaderField: "User-Agent") != nil, "Accept and User-Agent set")

    let equal = await run(current: "1.0.10", body: release("v1.0.10"))
    check((try? equal.get()) == .upToDate, "equal is up to date")
    let older = await run(current: "1.0.10", body: release("v1.0.9"))
    check((try? older.get()) == .upToDate, "current newer is up to date")
    let bare = await run(current: "2.0.0", body: release("1.9.9"))
    check((try? bare.get()) == .upToDate, "bare tag parses")

    expectError(await run(current: "1.0", body: release("v1.0.1")), .invalidCurrentVersion("1.0"), "invalid current")
    expectError(await run(current: "1.0.0", body: release("v1.0.x")), .invalidReleaseVersion("v1.0.x"), "invalid tag")
    expectError(await run(current: "1.0.0", body: release("v1.0.1-beta")), .invalidReleaseVersion("v1.0.1-beta"), "suffix tag")
    expectError(await run(current: "1.0.0", body: release("v1.1.0", draft: true)), .unstableRelease, "draft")
    expectError(await run(current: "1.0.0", body: release("v1.1.0", prerelease: true)), .unstableRelease, "prerelease")
    expectError(await run(current: "1.0.0", body: Data("not json".utf8)), .invalidPayload, "invalid JSON")
    expectError(await run(current: "1.0.0", body: Data("{}".utf8)), .invalidPayload, "missing fields")
    expectError(await run(current: "1.0.0", status: 404, body: Data()), .noPublishedRelease, "404")
    expectError(await run(current: "1.0.0", status: 403, body: Data()), .accessDenied, "403")
    expectError(await run(current: "1.0.0", status: 429, body: Data()), .rateLimited, "429")
    expectError(await run(current: "1.0.0", status: 500, body: Data()), .unexpectedStatus(500), "500")

    StubProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
    do {
        _ = try await checker.check(currentVersion: "1.0.0")
        check(false, "network failure must throw")
    } catch {
        check(!(error is ReleaseUpdateError), "network failure surfaces transport error")
    }
    print("UpdateChecks passed")
    exit(0)
}
_ = task
dispatchMain()
