import Foundation

public enum ReleaseUpdateResult: Equatable {
    case upToDate
    case available(version: String, url: URL)
}

public enum ReleaseUpdateSchedule {
    public static let interval: TimeInterval = 24 * 60 * 60

    public static func isDue(lastCheckedAt: Date?, now: Date) -> Bool {
        guard let lastCheckedAt else { return true }
        return now.timeIntervalSince(lastCheckedAt) >= interval
    }

    public static func delayUntilNextCheck(lastCheckedAt: Date?, now: Date) -> TimeInterval {
        guard let lastCheckedAt else { return 0 }
        return max(0, interval - max(0, now.timeIntervalSince(lastCheckedAt)))
    }
}

public enum ReleaseUpdateError: LocalizedError, Equatable {
    case invalidCurrentVersion(String)
    case invalidReleaseVersion(String)
    case noPublishedRelease
    case accessDenied
    case rateLimited
    case unexpectedStatus(Int)
    case nonHTTPResponse
    case invalidPayload
    case unstableRelease

    public var errorDescription: String? {
        switch self {
        case .invalidCurrentVersion(let value):
            return "The installed version “\(value)” is not a valid release number."
        case .invalidReleaseVersion(let value):
            return "The latest release tag “\(value)” is not a valid version number."
        case .noPublishedRelease:
            return "No published release was found on GitHub."
        case .accessDenied:
            return "GitHub refused the update check. Access may be restricted or rate limited. Try again later."
        case .rateLimited:
            return "GitHub is rate limiting update checks. Try again later."
        case .unexpectedStatus(let code):
            return "GitHub returned an unexpected response (HTTP \(code))."
        case .nonHTTPResponse:
            return "GitHub returned a response that was not HTTP."
        case .invalidPayload:
            return "GitHub returned release data that could not be read."
        case .unstableRelease:
            return "The latest GitHub release is a draft or prerelease."
        }
    }
}

public struct ReleaseUpdateChecker {
    public static let releaseURL = URL(string: "https://github.com/kaanakdeniz/obsidian-quick-capture/releases/latest")!
    static let apiURL = URL(string: "https://api.github.com/repos/kaanakdeniz/obsidian-quick-capture/releases/latest")!

    private let session: URLSession

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 20
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        self.session = URLSession(configuration: configuration)
    }

    public init(session: URLSession) {
        self.session = session
    }

    public func check(currentVersion: String) async throws -> ReleaseUpdateResult {
        guard let current = Self.parse(currentVersion) else {
            throw ReleaseUpdateError.invalidCurrentVersion(currentVersion)
        }
        var request = URLRequest(url: Self.apiURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "GET"
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ObsidianQuickCapture/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ReleaseUpdateError.nonHTTPResponse }
        switch http.statusCode {
        case 200: break
        case 404: throw ReleaseUpdateError.noPublishedRelease
        case 403: throw ReleaseUpdateError.accessDenied
        case 429: throw ReleaseUpdateError.rateLimited
        default: throw ReleaseUpdateError.unexpectedStatus(http.statusCode)
        }

        struct Payload: Decodable {
            let tag_name: String
            let draft: Bool
            let prerelease: Bool
        }
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: data)
        } catch {
            throw ReleaseUpdateError.invalidPayload
        }
        guard !payload.draft, !payload.prerelease else { throw ReleaseUpdateError.unstableRelease }
        guard let latest = Self.parse(payload.tag_name) else {
            throw ReleaseUpdateError.invalidReleaseVersion(payload.tag_name)
        }
        if current.lexicographicallyPrecedes(latest, by: Self.numericLess) {
            return .available(version: latest.map(String.init).joined(separator: "."), url: Self.releaseURL)
        }
        return .upToDate
    }

    private static func numericLess(_ a: Int, _ b: Int) -> Bool { a < b }

    // Accepts "1.2.3" or "v1.2.3": exactly three non-negative numeric components.
    public static func parse(_ raw: String) -> [Int]? {
        var text = raw
        if text.hasPrefix("v") { text.removeFirst() }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let value = Int(part) else { return nil }
            numbers.append(value)
        }
        return numbers
    }
}
