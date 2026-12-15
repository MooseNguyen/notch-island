import AppKit
import EventKit
import os

/// Today's events and reminders from EventKit. Never prompts at launch: access is
/// requested only when the user presses the button in the Calendar tab.
final class CalendarService: ObservableObject {
    @Published private(set) var auth: CalendarAuth
    @Published private(set) var events: [EventSnapshot] = []
    @Published private(set) var reminders: [ReminderSnapshot] = []
    @Published private(set) var now = Date()
    /// The month shown in the Calendar tab and the day picked in it.
    @Published private(set) var displayedMonth = Date()
    @Published private(set) var selectedDay = Calendar.current.startOfDay(for: Date())
    @Published private(set) var selectedEvents: [EventSnapshot] = []
    /// Start-of-day dates in the displayed month that have at least one event.
    @Published private(set) var eventDays: Set<Date> = []

    static let refreshInterval: TimeInterval = 30

    private let store = EKEventStore()
    private let activities: LiveActivityCenter
    private var timer: Timer?
    private var storeObserver: NSObjectProtocol?
    private var loadedDay = Date.distantPast
    private let log = Logger(subsystem: "dev.notchisland.app", category: "calendar")

    init(activities: LiveActivityCenter) {
        self.activities = activities
        auth = Self.currentAuth()
    }

    var nextMeeting: EventSnapshot? { CalendarAgenda.nextMeeting(events: events, now: now) }

    func start() {
        guard auth == .granted else { return }
        storeObserver = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.reload()
        }
        timer = Timer.scheduledTimer(withTimeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer?.tolerance = 5
        reload()
    }

    deinit {
        timer?.invalidate()
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
    }

    /// Picks up permission changes made in System Settings while the app is running.
    func refreshAuthorization() {
        let current = Self.currentAuth()
        guard current != auth else { return }
        auth = current
        if auth == .granted, timer == nil { start() }
    }

    func requestAccess() {
        Task { @MainActor in
            do {
                _ = try await store.requestFullAccessToEvents()
                _ = try? await store.requestFullAccessToReminders()
            } catch {
                log.error("Calendar access request failed: \(error.localizedDescription, privacy: .public)")
            }
            auth = Self.currentAuth()
            if auth == .granted, timer == nil { start() }
        }
    }

    var isSelectedDayToday: Bool { Calendar.current.isDate(selectedDay, inSameDayAs: now) }

    func select(day: Date) {
        selectedDay = Calendar.current.startOfDay(for: day)
        loadSelectedDay()
    }

    /// Moves the month view by `offset` months; 0 returns to the current month.
    func showMonth(offset: Int) {
        displayedMonth = offset == 0
            ? now
            : Calendar.current.date(byAdding: .month, value: offset, to: displayedMonth) ?? displayedMonth
        loadEventDays()
    }

    /// Adds `draft` to the default calendar and shows its day; the new event's identifier, or
    /// nil if it couldn't be saved.
    func add(_ draft: QuickEventDraft) -> String? {
        guard auth == .granted, let calendar = store.defaultCalendarForNewEvents else { return nil }
        let event = EKEvent(eventStore: store)
        event.title = draft.title
        event.startDate = draft.start
        event.endDate = draft.end
        event.isAllDay = draft.isAllDay
        event.calendar = calendar
        do {
            try store.save(event, span: .thisEvent)
        } catch {
            log.error("Saving a new event failed")
            return nil
        }
        select(day: draft.start)
        reload()
        return event.eventIdentifier
    }

    /// Removes an event added a moment ago (the Undo after Add).
    @discardableResult
    func removeAdded(_ identifier: String) -> Bool {
        guard let event = store.event(withIdentifier: identifier) else { return false }
        do {
            try store.remove(event, span: .thisEvent)
        } catch {
            log.error("Undoing a new event failed")
            return false
        }
        reload()
        return true
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        NSWorkspace.shared.open(url)
    }

    private static func currentAuth() -> CalendarAuth {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    private func reload() {
        now = Date()
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: now)
        // If the user was looking at "today", follow it into the new day.
        if selectedDay == loadedDay || loadedDay == .distantPast {
            selectedDay = dayStart
            displayedMonth = now
        }
        loadedDay = dayStart
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return }

        events = fetchEvents(from: dayStart, to: dayEnd)
        updateMeetingWing()
        loadSelectedDay()
        loadEventDays()

        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            reminders = []
            return
        }
        let reminderPredicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: dayEnd, calendars: nil)
        store.fetchReminders(matching: reminderPredicate) { [weak self] found in
            let snapshots = (found ?? []).map {
                ReminderSnapshot(id: $0.calendarItemIdentifier, title: $0.title ?? "Untitled", due: $0.dueDateComponents?.date)
            }
            DispatchQueue.main.async { self?.reminders = snapshots }
        }
    }

    private func fetchEvents(from start: Date, to end: Date) -> [EventSnapshot] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate)
            .map { EventSnapshot(
                id: $0.eventIdentifier ?? UUID().uuidString,
                title: $0.title ?? "Untitled",
                start: $0.startDate,
                end: $0.endDate,
                isAllDay: $0.isAllDay,
                joinURL: MeetingLink.find(url: $0.url, location: $0.location, notes: $0.notes)
            ) }
            .sorted { $0.start < $1.start }
    }

    private func loadSelectedDay() {
        guard auth == .granted else { return }
        if isSelectedDayToday {
            selectedEvents = events
            return
        }
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: selectedDay) else { return }
        selectedEvents = fetchEvents(from: selectedDay, to: end)
    }

    /// Marks every day of the displayed month that an event touches.
    private func loadEventDays() {
        guard auth == .granted, let month = Calendar.current.dateInterval(of: .month, for: displayedMonth) else { return }
        let calendar = Calendar.current
        var days = Set<Date>()
        for event in fetchEvents(from: month.start, to: month.end) {
            var day = calendar.startOfDay(for: max(event.start, month.start))
            // An event ending exactly at midnight does not touch the next day.
            let last = min(event.end.addingTimeInterval(-1), month.end)
            while day <= last {
                days.insert(day)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        eventDays = days
    }

    private func tick() {
        now = Date()
        // Roll over to the new day's agenda after midnight.
        if CalendarAgenda.needsReload(loadedDay: loadedDay, now: now) {
            reload()
        } else {
            updateMeetingWing()
        }
    }

    private func updateMeetingWing() {
        let example = LiveActivity.meeting(title: "", startsIn: 0)
        guard let meeting = nextMeeting, CalendarAgenda.showsWing(for: meeting, now: now) else {
            activities.clear(kindOf: example)
            return
        }
        activities.post(.meeting(title: meeting.title, startsIn: meeting.start.timeIntervalSince(now)))
    }
}
