import Testing
@testable import NotchIslandKit

struct AppVersionTests {
    @Test func readsPlainAndTaggedVersions() {
        #expect(AppVersion("1.2.3") == AppVersion(major: 1, minor: 2, patch: 3))
        #expect(AppVersion("v1.2.3") == AppVersion(major: 1, minor: 2, patch: 3))
        #expect(AppVersion(" 1.0.0\n") == AppVersion(major: 1, minor: 0, patch: 0))
    }

    @Test func rejectsAnythingElse() {
        for text in ["", "1.2", "1.2.3-beta", "1.2.3.4", "x1.2.3", "v", "1..3", "12345.0.0", "１.２.３"] {
            #expect(AppVersion(text) == nil, "\(text)")
        }
    }

    @Test func comparesNumerically() {
        #expect(AppVersion("1.10.0")! > AppVersion("1.9.9")!)
        #expect(AppVersion("2.0.0")! > AppVersion("1.99.99")!)
        #expect(AppVersion("1.0.1")! > AppVersion("1.0.0")!)
        #expect(!(AppVersion("1.0.0")! < AppVersion("v1.0.0")!))
    }

    @Test func printsWithoutPrefix() {
        #expect(AppVersion("v3.4.5")!.description == "3.4.5")
    }
}

struct GitHubReleasesTests {
    let current = #"{"tag_name":"v1.1.0","draft":false,"prerelease":false,"html_url":"https://example.com/evil"}"#

    @Test func readsTheLatestRelease() {
        let release = GitHubReleases.latest(from: utf8(current))
        #expect(release?.version == AppVersion("1.1.0"))
    }

    @Test func downloadPageIsBuiltFromTheVersionNotTheServerLink() {
        let release = GitHubReleases.latest(from: utf8(current))
        #expect(release?.page == url("https://github.com/MooseNguyen/notch-island/releases/tag/v1.1.0"))
    }

    @Test func skipsDraftsAndPrereleases() {
        #expect(GitHubReleases.latest(from: utf8(#"{"tag_name":"v1.1.0","draft":true,"prerelease":false}"#)) == nil)
        #expect(GitHubReleases.latest(from: utf8(#"{"tag_name":"v1.1.0","draft":false,"prerelease":true}"#)) == nil)
    }

    @Test func rejectsBadAnswers() {
        #expect(GitHubReleases.latest(from: garbageData()) == nil)
        #expect(GitHubReleases.latest(from: utf8(#"{"tag_name":"nightly"}"#)) == nil)
        #expect(GitHubReleases.latest(from: utf8(#"{"message":"Not Found"}"#)) == nil)
    }

    @Test func asksTheRepositoryAPI() {
        #expect(GitHubReleases.latestURL == url("https://api.github.com/repos/MooseNguyen/notch-island/releases/latest"))
    }
}

struct UpdateScheduleTests {
    let now = date(1_000_000)

    @Test func dueWhenNeverChecked() {
        #expect(UpdateSchedule.isDue(lastCheck: nil, lastFailure: nil, now: now))
    }

    @Test func dailyAfterASuccess() {
        #expect(!UpdateSchedule.isDue(lastCheck: date(1_000_000 - 23 * 3600), lastFailure: nil, now: now))
        #expect(UpdateSchedule.isDue(lastCheck: date(1_000_000 - 25 * 3600), lastFailure: nil, now: now))
    }

    @Test func hourlyRetryAfterAFailure() {
        #expect(!UpdateSchedule.isDue(lastCheck: nil, lastFailure: date(1_000_000 - 1800), now: now))
        #expect(UpdateSchedule.isDue(lastCheck: nil, lastFailure: date(1_000_000 - 7200), now: now))
    }
}

struct BuildInfoTests {
    @Test func releaseBuildsAreMarked() {
        let build = BuildInfo(info: ["CFBundleShortVersionString": "1.0.0", "NotchIslandReleaseBuild": true])
        #expect(build.version == AppVersion("1.0.0"))
        #expect(build.isRelease)
    }

    @Test func sourceBuildsAreNot() {
        let build = BuildInfo(info: ["CFBundleShortVersionString": "0.1.0"])
        #expect(build.version == AppVersion("0.1.0"))
        #expect(!build.isRelease)
        #expect(BuildInfo(info: [:]).version == nil)
    }
}

struct UpdateServiceTests {
    let releases = FakeReleases()
    let defaults = freshDefaults()
    let activities = LiveActivityCenter()

    func service(version: String = "1.0.0", release: Bool = true, autoCheck: Bool = true) -> UpdateService {
        let settings = AppSettings(defaults: defaults)
        settings.checkForUpdates = autoCheck
        let build = BuildInfo(info: ["CFBundleShortVersionString": version, "NotchIslandReleaseBuild": release])
        return UpdateService(build: build, settings: settings, activities: activities, defaults: defaults, fetch: releases.fetch)
    }

    @Test func checksForUpdatesByDefault() {
        #expect(AppSettings(defaults: freshDefaults()).checkForUpdates)
    }

    @Test func aNewerReleaseIsOfferedAndAnnounced() {
        let updates = service()
        updates.start()
        #expect(releases.requests == 1)
        #expect(updates.status == .available(GitHubReleases.latest(from: utf8(releases.answer!))!))
        #expect(activities.current == .update(version: "1.1.0"))
    }

    @Test func theSameOrAnOlderReleaseMeansUpToDate() {
        let same = service(version: "1.1.0")
        same.checkNow()
        #expect(same.status == .upToDate)
        let newer = service(version: "2.0.0")
        newer.checkNow()
        #expect(newer.status == .upToDate)
        #expect(activities.current == nil)
    }

    @Test func eachVersionIsAnnouncedOnce() {
        service().checkNow()
        activities.clear(kindOf: .update(version: "1.1.0"))
        let later = service()
        later.checkNow()
        #expect(later.status == .available(GitHubReleases.latest(from: utf8(releases.answer!))!))
        #expect(activities.current == nil)
    }

    @Test func sourceBuildsOnlyCheckWhenAsked() {
        let updates = service(version: "0.1.0", release: false)
        updates.start()
        #expect(releases.requests == 0)
        updates.checkNow()
        #expect(releases.requests == 1)
    }

    @Test func theSwitchTurnsAutomaticChecksOff() {
        service(autoCheck: false).start()
        #expect(releases.requests == 0)
    }

    @Test func aRecentCheckIsNotRepeatedOnRelaunch() {
        service().start()
        service().start()
        #expect(releases.requests == 1)
    }

    @Test func aFailedCheckIsReported() {
        releases.answer = nil
        let updates = service()
        updates.checkNow()
        #expect(updates.status == .failed)
        #expect(activities.current == nil)
    }
}

struct UpdateActivityTests {
    let update = LiveActivity.update(version: "1.1.0")

    @Test func sitsBetweenAlertsAndTheMicrophone() {
        #expect(LiveActivity.batteryAlert(.macFull).priority < update.priority)
        #expect(update.priority < LiveActivity.microphone(.cannotMute).priority)
    }

    @Test func isWideAndCheerful() {
        #expect(update.isWide)
        #expect(FaceMood.resolve(isOpen: false, activity: update, idleSeconds: 0) == .happy)
    }
}
