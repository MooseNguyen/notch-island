import SwiftUI

/// Two rows of widget cards.
struct IslandTabView: View {
    let environment: AppEnvironment
    let onOpenTab: (DockTab) -> Void

    var body: some View {
        VStack(spacing: IslandWidgetKind.spacing) {
            ForEach(IslandWidgetKind.rows, id: \.self) { row in
                HStack(spacing: IslandWidgetKind.spacing) {
                    ForEach(row) { kind in
                        card(for: kind)
                            .frame(width: kind.cardWidth, height: IslandWidgetKind.cardHeight)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { environment.bluetooth.setVisible(true) }
        .onDisappear { environment.bluetooth.setVisible(false) }
    }

    @ViewBuilder private func card(for kind: IslandWidgetKind) -> some View {
        switch kind {
        case .battery: MacCard(power: environment.power, bluetooth: environment.bluetooth)
        case .worldClock: WorldClockCard(settings: environment.settings, weather: environment.weather)
        case .today:
            TodayCard(
                pomodoro: environment.pomodoro,
                clipboard: environment.clipboard,
                tray: environment.tray,
                calendar: environment.calendar
            )
        case .nowPlaying: NowPlayingCard(nowPlaying: environment.nowPlaying, audio: environment.audioOutput, onOpen: { onOpenTab(.music) })
        case .system: SystemCard(stats: environment.systemStats)
        case .nextMeeting: NextMeetingCard(calendar: environment.calendar)
        case .mirror: MirrorCard(camera: environment.camera)
        case .dev: DevCard(service: environment.dev, ci: environment.ci, onOpenDev: { onOpenTab(.dev) })
        }
    }
}

private struct MacCard: View {
    @ObservedObject var power: PowerService
    @ObservedObject var bluetooth: BluetoothService

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    CardTitle(text: "Mac", symbol: "laptopcomputer")
                    Spacer()
                    if let snapshot = power.snapshot {
                        Text("\(snapshot.percent)%")
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(tint(snapshot))
                    }
                }
                if let snapshot = power.snapshot {
                    Meter(value: Double(snapshot.percent) / 100, tint: tint(snapshot))
                    Text(detail(snapshot))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(2)
                } else {
                    Text("No battery").font(.system(size: 11)).foregroundStyle(Theme.secondaryText)
                }
                if !bluetooth.devices.isEmpty {
                    Divider().overlay(Color.white.opacity(0.15))
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(bluetooth.devices.prefix(BluetoothParser.maxShown)) { device in
                            deviceRow(device)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func deviceRow(_ device: BluetoothDevice) -> some View {
        HStack(spacing: 5) {
            Image(systemName: device.symbol)
                .font(.system(size: 10))
                .frame(width: 14)
            Text(device.batterySummary ?? device.name)
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(lowestPercent(device).map { $0 <= 20 } == true ? Color.red : Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .help(device.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(device.batterySummary.map { "\(device.name), \($0)" } ?? device.name)
    }

    private func lowestPercent(_ device: BluetoothDevice) -> Int? {
        device.batteries.map(\.percent).min()
    }

    private func tint(_ snapshot: PowerSnapshot) -> Color {
        snapshot.percent <= 20 && !snapshot.onAC ? .red : .green
    }

    private func detail(_ snapshot: PowerSnapshot) -> String {
        let source = snapshot.isCharging ? "Charging" : snapshot.onAC ? "Power Adapter" : "On Battery"
        guard let health = snapshot.healthPercent else { return source }
        return "\(source) · Health \(health)%"
    }
}

/// Clock & Weather: the weather where you are on top, the local time and one other city below.
/// Icon, temperature, condition (or when it was last updated) and today's high/low; or what
/// is missing to show them.
private struct WeatherLine: View {
    @ObservedObject var weather: WeatherService

    var body: some View {
        Group {
            if let report = weather.report {
                reportLine(report)
            } else if weather.access == .denied {
                Button(action: weather.openLocationSettings) {
                    Label("Allow location…", systemImage: "location.slash")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.orange)
                .help("Weather uses your approximate location")
            } else {
                Label(weather.lastRefreshFailed ? "Weather unavailable" : "Loading weather…", systemImage: "cloud")
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .font(.system(size: 10, weight: .semibold))
        .lineLimit(1)
        .frame(height: 20)
    }

    private func reportLine(_ report: WeatherReport) -> some View {
        let fahrenheit = WeatherFormat.prefersFahrenheit
        let detail = weather.lastRefreshFailed
            ? WeatherFormat.updated(at: report.fetchedAt)
            : WeatherCondition.label(code: report.code)
        let highLow = WeatherFormat.highLow(high: report.high, low: report.low, fahrenheit: fahrenheit)
        return HStack(spacing: 5) {
            Image(systemName: WeatherCondition.symbol(code: report.code, isDay: report.isDay))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 14))
            Text(WeatherFormat.temperature(report.temperature, fahrenheit: fahrenheit))
                .font(.system(size: 15, weight: .bold, design: .rounded))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    Text(detail).foregroundStyle(Theme.secondaryText)
                    Spacer(minLength: 2)
                    if let highLow { Text(highLow).foregroundStyle(Theme.secondaryText) }
                }
                HStack(spacing: 5) {
                    Spacer(minLength: 2)
                    if let highLow { Text(highLow).foregroundStyle(Theme.secondaryText) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weather")
        .accessibilityValue([WeatherFormat.temperature(report.temperature, fahrenheit: fahrenheit), detail, highLow].compactMap { $0 }.joined(separator: ", "))
        .help(WeatherCondition.label(code: report.code) + " · " + WeatherFormat.updated(at: report.fetchedAt))
    }
}

private struct WorldClockCard: View {
    @ObservedObject var settings: AppSettings
    let weather: WeatherService

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                WeatherLine(weather: weather)
                clocks
            }
        }
        .onAppear { weather.setVisible(true) }
        .onDisappear { weather.setVisible(false) }
    }

    private var clocks: some View {
            TimelineView(.everyMinute) { context in
                let local = TimeZone.current
                HStack(spacing: 8) {
                    column(
                        city: WorldClock.cityName(local.identifier),
                        time: context.date,
                        zone: local,
                        day: "Today",
                        detail: "Local time",
                        detailColor: Theme.secondaryText
                    )
                    if let remote = WorldClock.zones(from: settings.worldClocks).first(where: { $0 != local }) {
                        Divider().overlay(Color.white.opacity(0.2))
                        column(
                            city: WorldClock.cityName(remote.identifier),
                            time: context.date,
                            zone: remote,
                            day: WorldClock.dayLabel(in: remote, relativeTo: local, at: context.date),
                            detail: WorldClock.offsetLabel(remote, relativeTo: local, at: context.date),
                            detailColor: Theme.accent
                        )
                    }
                }
            }
    }

    private func column(city: String, time: Date, zone: TimeZone, day: String, detail: String, detailColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(city).font(.system(size: 11, weight: .bold)).lineLimit(1)
            Spacer(minLength: 0)
            Text(time.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)))
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(day).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.secondaryText)
            Text(detail).font(.system(size: 10, weight: .semibold)).foregroundStyle(detailColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct TodayCard: View {
    @ObservedObject var pomodoro: PomodoroService
    @ObservedObject var clipboard: ClipboardService
    @ObservedObject var tray: TrayStore
    @ObservedObject var calendar: CalendarService

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 3) {
                Text("TODAY")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.secondaryText)
                row("Focus", symbol: "timer", color: .orange, value: "\(pomodoro.state.completedFocusSessions)")
                row("Copies", symbol: "doc.on.clipboard.fill", color: .green,
                    value: "\(TodaySummary.copies(in: clipboard.items, now: Date()))")
                row("Tray", symbol: "tray.fill", color: .cyan, value: "\(tray.items.count)")
                row("Events", symbol: "calendar", color: .purple,
                    value: calendar.auth == .granted ? "\(calendar.events.count)" : "–")
            }
        }
    }

    private func row(_ title: String, symbol: String, color: Color, value: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 16)
            Text(title)
            Spacer()
            Text(value).monospacedDigit().fontWeight(.bold)
        }
        .font(.system(size: 11, weight: .medium))
        .accessibilityElement(children: .combine)
    }
}

private struct SystemCard: View {
    @ObservedObject var stats: SystemStats

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                CardTitle(text: "System", symbol: "cpu")
                meter("CPU", value: Double(stats.cpuPercent) / 100, tint: .cyan)
                meter("RAM", value: stats.memoryFraction, tint: .yellow)
                HStack(spacing: 6) {
                    Circle().fill(color(for: stats.thermal)).frame(width: 8, height: 8)
                    Text(stats.thermal.label).font(.system(size: 10, weight: .semibold))
                    Spacer()
                    Text("Thermal").font(.system(size: 10)).foregroundStyle(Theme.secondaryText)
                }
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down").foregroundStyle(.green)
                    Text(NetworkRate.label(stats.network.download))
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up").foregroundStyle(.blue)
                    Text(NetworkRate.label(stats.network.upload))
                }
                .font(.system(size: 10, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Network")
                .accessibilityValue("Download \(NetworkRate.label(stats.network.download)), upload \(NetworkRate.label(stats.network.upload))")
            }
        }
        .onAppear(perform: stats.beginWatching)
        .onDisappear(perform: stats.endWatching)
    }

    private func meter(_ title: String, value: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int((value * 100).rounded()))%").monospacedDigit()
            }
            .font(.system(size: 10, weight: .semibold))
            Meter(value: value, tint: tint)
        }
    }

    private func color(for level: ThermalLevel) -> Color {
        switch level.state {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        default: return .red
        }
    }
}

private struct NextMeetingCard: View {
    @ObservedObject var calendar: CalendarService

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                CardTitle(text: "Next meeting", symbol: "video.fill")
                Spacer(minLength: 0)
                if calendar.auth != .granted {
                    Text("Allow calendar access in the Calendar tab.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                } else if let meeting = calendar.nextMeeting {
                    Text(CalendarAgenda.countdown(to: meeting.start, now: calendar.now))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(meeting.title).font(.system(size: 11, weight: .bold)).lineLimit(1)
                    HStack {
                        Text(meeting.start.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.secondaryText)
                        Spacer(minLength: 4)
                        if let joinURL = meeting.joinURL {
                            JoinButton(url: joinURL)
                        }
                    }
                } else {
                    Text("No more meetings today.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .onAppear(perform: calendar.refreshAuthorization)
    }
}
