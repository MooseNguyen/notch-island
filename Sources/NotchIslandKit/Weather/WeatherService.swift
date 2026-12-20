import AppKit
import CoreLocation
import Observation
import os

/// Weather where the Mac is. It only works while the Clock & Weather card is on screen: then
/// it asks Location Services for a rough position (about 1 km) at most every half hour and
/// sends it, rounded, to Open-Meteo. macOS asks for Location access the first time the card
/// shows. Nothing is stored on disk.
@Observable
final class WeatherService: NSObject, CLLocationManagerDelegate {
    private(set) var report: WeatherReport?
    private(set) var access: LocationAccess
    /// True when the latest attempt failed; `report` then still holds the last good one.
    private(set) var lastRefreshFailed = false

    private let manager = CLLocationManager()
    private let session: URLSession
    @ObservationIgnored private var viewers = ViewerCount()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var lastFailure: Date?
    private let log = Logger(subsystem: "dev.notchisland.app", category: "weather")

    /// How often a visible card checks whether a refresh is due.
    static let checkInterval: TimeInterval = 60
    /// A forecast answer is a few hundred bytes; anything far bigger is not one.
    static let maxResponseBytes = 100_000

    override init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        session = URLSession(configuration: configuration)
        access = LocationAccess(rawStatus: manager.authorizationStatus.rawValue)
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func setVisible(_ visible: Bool) {
        switch viewers.set(visible) {
        case .started:
            refreshIfDue()
            timer = Timer.scheduledTimer(withTimeInterval: Self.checkInterval, repeats: true) { [weak self] _ in
                self?.refreshIfDue()
            }
        case .stopped:
            timer?.invalidate()
            timer = nil
        case .unchanged:
            break
        }
    }

    func openLocationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") else { return }
        NSWorkspace.shared.open(url)
    }

    private func refreshIfDue() {
        guard viewers.isActive, !loading,
              WeatherSchedule.isDue(lastFetch: report?.fetchedAt, lastFailure: lastFailure, now: Date()) else { return }
        switch access {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied:
            break
        case .granted:
            loading = true
            manager.requestLocation()
        }
    }

    // MARK: - CLLocationManagerDelegate (main thread)

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        access = LocationAccess(rawStatus: manager.authorizationStatus.rawValue)
        refreshIfDue()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard loading else { return }
        guard let coordinate = locations.last?.coordinate,
              let url = OpenMeteo.url(latitude: coordinate.latitude, longitude: coordinate.longitude) else {
            fail("No usable location")
            return
        }
        fetch(url)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard loading else { return }
        fail("Location unavailable")
    }

    // MARK: - Network

    private func fetch(_ url: URL) {
        session.dataTask(with: url) { [weak self] data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let report = ok ? data.flatMap { data in
                data.count <= Self.maxResponseBytes ? OpenMeteo.report(from: data, fetchedAt: Date()) : nil
            } : nil
            DispatchQueue.main.async {
                guard let self else { return }
                if let report {
                    self.report = report
                    self.lastRefreshFailed = false
                    self.lastFailure = nil
                    self.loading = false
                } else {
                    self.fail("Forecast request failed")
                }
            }
        }.resume()
    }

    /// `reason` is a fixed phrase: no coordinates or server text reach the log.
    private func fail(_ reason: StaticString) {
        loading = false
        lastFailure = Date()
        lastRefreshFailed = true
        log.error("\(reason, privacy: .public)")
    }
}
