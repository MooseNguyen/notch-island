import Testing
@testable import NotchIslandKit

struct OpenMeteoRequestTests {
    @Test func coordinatesAreRoundedToAboutOneKilometre() {
        #expect(OpenMeteo.rounded(10.776_89) == 10.78)
        #expect(OpenMeteo.rounded(-33.868_82) == -33.87)
        #expect(OpenMeteo.rounded(106.700_4) == 106.7)
    }

    @Test func requestURL() throws {
        let url = try #require(OpenMeteo.url(latitude: 10.776_89, longitude: 106.700_4))
        #expect(url.absoluteString == "https://api.open-meteo.com/v1/forecast?latitude=10.78&longitude=106.7"
            + "&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min"
            + "&timezone=auto&forecast_days=1")
    }

    @Test func impossibleCoordinatesMakeNoRequest() {
        #expect(OpenMeteo.url(latitude: 91, longitude: 0) == nil)
        #expect(OpenMeteo.url(latitude: 0, longitude: -181) == nil)
        #expect(OpenMeteo.url(latitude: .nan, longitude: 0) == nil)
    }
}

struct OpenMeteoParserTests {
    let sample = #"{"latitude":10.75,"current":{"time":"2026-12-15T14:00","interval":900,"temperature_2m":31.2,"weather_code":2,"is_day":1},"daily":{"time":["2026-12-15"],"temperature_2m_max":[33.1],"temperature_2m_min":[25.0]}}"#

    @Test func readsTheReport() throws {
        let report = try #require(OpenMeteo.report(from: utf8(sample), fetchedAt: unixDate(1_000)))
        #expect(report.temperature == 31.2)
        #expect(report.high == 33.1)
        #expect(report.low == 25.0)
        #expect(report.code == 2)
        #expect(report.isDay)
        #expect(report.fetchedAt == unixDate(1_000))
    }

    @Test func nightIsRead() throws {
        let night = #"{"current":{"temperature_2m":24,"weather_code":0,"is_day":0}}"#
        #expect(OpenMeteo.report(from: utf8(night), fetchedAt: unixDate(0))?.isDay == false)
    }

    @Test func missingHighAndLowAreAllowed() throws {
        let line = #"{"current":{"temperature_2m":-4,"weather_code":71,"is_day":1}}"#
        let report = try #require(OpenMeteo.report(from: utf8(line), fetchedAt: unixDate(0)))
        #expect(report.temperature == -4)
        #expect(report.high == nil && report.low == nil)
    }

    @Test func badResponsesAreRejected() {
        #expect(OpenMeteo.report(from: utf8("not json"), fetchedAt: unixDate(0)) == nil)
        #expect(OpenMeteo.report(from: utf8(#"{"error":true,"reason":"bad"}"#), fetchedAt: unixDate(0)) == nil)
        #expect(OpenMeteo.report(from: utf8(#"{"current":{"weather_code":1,"is_day":1}}"#), fetchedAt: unixDate(0)) == nil)
        #expect(OpenMeteo.report(from: utf8(#"{"current":{"temperature_2m":"hot","weather_code":1}}"#), fetchedAt: unixDate(0)) == nil)
        #expect(OpenMeteo.report(from: utf8(#"{"current":{"temperature_2m":500,"weather_code":1}}"#), fetchedAt: unixDate(0)) == nil)
        #expect(OpenMeteo.report(from: utf8(#"{"current":{"temperature_2m":20,"weather_code":1234}}"#), fetchedAt: unixDate(0)) == nil)
    }
}

struct WeatherConditionTests {
    @Test func symbols() {
        #expect(WeatherCondition.symbol(code: 0, isDay: true) == "sun.max.fill")
        #expect(WeatherCondition.symbol(code: 0, isDay: false) == "moon.stars.fill")
        #expect(WeatherCondition.symbol(code: 2, isDay: true) == "cloud.sun.fill")
        #expect(WeatherCondition.symbol(code: 2, isDay: false) == "cloud.moon.fill")
        #expect(WeatherCondition.symbol(code: 3, isDay: true) == "cloud.fill")
        #expect(WeatherCondition.symbol(code: 45, isDay: true) == "cloud.fog.fill")
        #expect(WeatherCondition.symbol(code: 53, isDay: true) == "cloud.drizzle.fill")
        #expect(WeatherCondition.symbol(code: 61, isDay: true) == "cloud.rain.fill")
        #expect(WeatherCondition.symbol(code: 82, isDay: true) == "cloud.heavyrain.fill")
        #expect(WeatherCondition.symbol(code: 73, isDay: true) == "cloud.snow.fill")
        #expect(WeatherCondition.symbol(code: 95, isDay: true) == "cloud.bolt.rain.fill")
    }

    @Test func labels() {
        #expect(WeatherCondition.label(code: 0) == "Clear")
        #expect(WeatherCondition.label(code: 2) == "Partly cloudy")
        #expect(WeatherCondition.label(code: 3) == "Cloudy")
        #expect(WeatherCondition.label(code: 63) == "Rain")
        #expect(WeatherCondition.label(code: 81) == "Showers")
        #expect(WeatherCondition.label(code: 99) == "Thunderstorm")
    }

    @Test func onlyKnownCodesAreValid() {
        #expect(WeatherCondition.isKnown(0))
        #expect(WeatherCondition.isKnown(99))
        #expect(!WeatherCondition.isKnown(4))
        #expect(!WeatherCondition.isKnown(100))
    }
}

struct WeatherFormatTests {
    @Test func celsiusAndFahrenheit() {
        #expect(WeatherFormat.temperature(31.4, fahrenheit: false) == "31°")
        #expect(WeatherFormat.temperature(-0.4, fahrenheit: false) == "0°")
        #expect(WeatherFormat.temperature(-4.6, fahrenheit: false) == "-5°")
        #expect(WeatherFormat.temperature(31.4, fahrenheit: true) == "89°")
    }

    @Test func highLow() {
        #expect(WeatherFormat.highLow(high: 33.1, low: 25, fahrenheit: false) == "H33 L25")
        #expect(WeatherFormat.highLow(high: nil, low: 25, fahrenheit: false) == nil)
    }

    @Test func age() {
        #expect(WeatherFormat.updated(at: utc(2026, 12, 15, 7, 5), in: zone("UTC")) == "Updated 07:05")
    }
}

struct WeatherScheduleTests {
    @Test func refreshesEveryHalfHour() {
        #expect(WeatherSchedule.isDue(lastFetch: nil, now: unixDate(0)))
        #expect(!WeatherSchedule.isDue(lastFetch: unixDate(0), now: unixDate(1_799)))
        #expect(WeatherSchedule.isDue(lastFetch: unixDate(0), now: unixDate(1_800)))
        // A clock that moved backwards also refreshes.
        #expect(WeatherSchedule.isDue(lastFetch: unixDate(5_000), now: unixDate(1_000)))
    }

    @Test func failuresRetrySooner() {
        #expect(!WeatherSchedule.isDue(lastFetch: nil, lastFailure: unixDate(0), now: unixDate(299)))
        #expect(WeatherSchedule.isDue(lastFetch: nil, lastFailure: unixDate(0), now: unixDate(300)))
    }
}

struct LocationAccessTests {
    @Test func fromCoreLocationStatus() {
        #expect(LocationAccess(rawStatus: 0) == .notDetermined)
        #expect(LocationAccess(rawStatus: 1) == .denied)
        #expect(LocationAccess(rawStatus: 2) == .denied)
        #expect(LocationAccess(rawStatus: 3) == .granted)
        #expect(LocationAccess(rawStatus: 4) == .granted)
    }
}
