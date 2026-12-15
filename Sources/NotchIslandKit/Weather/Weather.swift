import Foundation

/// Current weather where the Mac is, from Open-Meteo. Temperatures are in °C.
struct WeatherReport: Equatable {
    let temperature: Double
    let high: Double?
    let low: Double?
    /// WMO weather code (see `WeatherCondition`).
    let code: Int
    let isDay: Bool
    let fetchedAt: Date
}

/// Builds the request and reads the answer of https://open-meteo.com (free, no API key).
enum OpenMeteo {
    /// Coordinates sent are rounded to two decimals (about 1 km), enough for a forecast.
    static func rounded(_ coordinate: Double) -> Double {
        (coordinate * 100).rounded() / 100
    }

    static func url(latitude: Double, longitude: Double) -> URL? {
        guard latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "api.open-meteo.com"
        parts.path = "/v1/forecast"
        parts.queryItems = [
            URLQueryItem(name: "latitude", value: String(rounded(latitude))),
            URLQueryItem(name: "longitude", value: String(rounded(longitude))),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]
        return parts.url
    }

    /// Plausible air temperatures; anything else is a broken answer.
    private static let temperatureRange = -100.0...70.0

    /// nil unless the answer has a sensible current temperature and a known weather code.
    static func report(from data: Data, fetchedAt: Date) -> WeatherReport? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = root["current"] as? [String: Any],
              let temperature = temperatureValue(current["temperature_2m"]),
              let code = (current["weather_code"] as? NSNumber)?.intValue,
              WeatherCondition.isKnown(code) else { return nil }
        let daily = root["daily"] as? [String: Any]
        return WeatherReport(
            temperature: temperature,
            high: temperatureValue((daily?["temperature_2m_max"] as? [Any])?.first),
            low: temperatureValue((daily?["temperature_2m_min"] as? [Any])?.first),
            code: code,
            isDay: (current["is_day"] as? NSNumber)?.intValue != 0,
            fetchedAt: fetchedAt
        )
    }

    private static func temperatureValue(_ value: Any?) -> Double? {
        // JSON booleans are NSNumbers too; only real numbers count.
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let celsius = number.doubleValue
        return temperatureRange.contains(celsius) ? celsius : nil
    }
}

/// WMO weather codes as used by Open-Meteo: an SF Symbol and a short label.
enum WeatherCondition {
    private static let known: Set<Int> = [0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67,
                                          71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 99]

    static func isKnown(_ code: Int) -> Bool { known.contains(code) }

    static func symbol(code: Int, isDay: Bool) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...57: return "cloud.drizzle.fill"
        case 65, 67, 82: return "cloud.heavyrain.fill"
        case 61...67, 80, 81: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func label(code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Cloudy"
        case 45, 48: return "Fog"
        case 51...57: return "Drizzle"
        case 65, 67: return "Heavy rain"
        case 61...67: return "Rain"
        case 80...82: return "Showers"
        case 71...77, 85, 86: return "Snow"
        case 95...99: return "Thunderstorm"
        default: return "Cloudy"
        }
    }
}

enum WeatherFormat {
    /// Whether the user's region uses °F.
    static var prefersFahrenheit: Bool { Locale.current.measurementSystem == .us }

    /// "31°" (rounded, in °C or °F).
    static func temperature(_ celsius: Double, fahrenheit: Bool) -> String {
        let value = fahrenheit ? celsius * 9 / 5 + 32 : celsius
        return String(Int(value.rounded())) + "°"
    }

    /// "H33 L25", or nil when either is unknown.
    static func highLow(high: Double?, low: Double?, fahrenheit: Bool) -> String? {
        guard let high, let low else { return nil }
        return "H" + temperature(high, fahrenheit: fahrenheit).dropLast() + " L" + temperature(low, fahrenheit: fahrenheit).dropLast()
    }

    /// "Updated 07:05", shown when the latest refresh failed.
    static func updated(at date: Date, in zone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = "HH:mm"
        return "Updated " + formatter.string(from: date)
    }
}

enum WeatherSchedule {
    static let refreshInterval: TimeInterval = 30 * 60
    static let retryInterval: TimeInterval = 5 * 60

    /// Refresh when the last report is half an hour old (or the clock went backwards), but
    /// wait five minutes after a failure.
    static func isDue(lastFetch: Date?, lastFailure: Date? = nil, now: Date) -> Bool {
        if let lastFailure, now.timeIntervalSince(lastFailure) >= 0, now.timeIntervalSince(lastFailure) < retryInterval {
            return false
        }
        guard let lastFetch else { return true }
        let age = now.timeIntervalSince(lastFetch)
        return age < 0 || age >= refreshInterval
    }
}

enum LocationAccess: Equatable {
    case notDetermined, denied, granted

    /// From `CLAuthorizationStatus.rawValue`: 0 not determined, 1/2 restricted/denied,
    /// 3/4 authorized.
    init(rawStatus: Int32) {
        switch rawStatus {
        case 0: self = .notDetermined
        case 3, 4: self = .granted
        default: self = .denied
        }
    }
}
