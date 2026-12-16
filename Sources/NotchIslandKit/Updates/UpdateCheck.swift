import Foundation

/// A release version, "1.2.3" (a leading "v" from a git tag is accepted).
struct AppVersion: Comparable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int

    init(major: Int, minor: Int, patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") { text.removeFirst() }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard (1...4).contains(part.count), part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let number = Int(part) else { return nil }
            numbers.append(number)
        }
        self.init(major: numbers[0], minor: numbers[1], patch: numbers[2])
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

/// The newest published release and where to download it.
struct LatestRelease: Equatable {
    let version: AppVersion
    let page: URL
}

/// Reads the newest release from GitHub's public API.
enum GitHubReleases {
    static let latestURL = URL(string: "https://api.github.com/repos/MooseNguyen/notch-island/releases/latest")!
    static let releasesPage = URL(string: "https://github.com/MooseNguyen/notch-island/releases")!

    private struct Answer: Decodable {
        let tag_name: String
        let draft: Bool?
        let prerelease: Bool?
    }

    /// The download page is built from the version, never taken from the answer, so only
    /// this repository's Releases page can ever be opened.
    static func latest(from data: Data) -> LatestRelease? {
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data),
              answer.draft != true, answer.prerelease != true,
              let version = AppVersion(answer.tag_name) else { return nil }
        return LatestRelease(version: version, page: releasesPage.appendingPathComponent("tag").appendingPathComponent("v\(version)"))
    }
}

/// Automatic checks run once a day; after a failure, again an hour later.
enum UpdateSchedule {
    static let interval: TimeInterval = 24 * 3600
    static let retryAfterFailure: TimeInterval = 3600

    static func isDue(lastCheck: Date?, lastFailure: Date?, now: Date) -> Bool {
        if let lastFailure, now.timeIntervalSince(lastFailure) < retryAfterFailure { return false }
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval
    }
}

/// What the running app is. Release builds carry `NotchIslandReleaseBuild` (set by
/// `scripts/bundle.sh` when VERSION is given); builds from source don't check on their own.
struct BuildInfo {
    static let releaseKey = "NotchIslandReleaseBuild"

    let version: AppVersion?
    let isRelease: Bool

    init(info: [String: Any]) {
        version = (info["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init)
        isRelease = info[Self.releaseKey] as? Bool ?? false
    }

    static let main = BuildInfo(info: Bundle.main.infoDictionary ?? [:])
}

enum UpdateStatus: Equatable {
    case idle, checking, upToDate, failed
    case available(LatestRelease)
}
