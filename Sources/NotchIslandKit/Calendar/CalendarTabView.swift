import SwiftUI

struct CalendarTabView: View {
    @ObservedObject var service: CalendarService

    var body: some View {
        content.onAppear(perform: service.refreshAuthorization)
    }

    @ViewBuilder private var content: some View {
        if let message = CalendarAgenda.message(for: service.auth) {
            VStack(spacing: 10) {
                EmptyTabMessage(symbol: "calendar.badge.exclamationmark", text: message)
                    .frame(maxHeight: 70)
                Button(service.auth == .notDetermined ? "Allow Access" : "Open Privacy Settings") {
                    service.auth == .notDetermined ? service.requestAccess() : service.openPrivacySettings()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HStack(alignment: .top, spacing: 10) {
                Card { MonthView(service: service) }
                    .frame(width: 470)

                Card {
                    VStack(alignment: .leading, spacing: 6) {
                        QuickEventField(service: service)
                        Text(service.isSelectedDayToday ? "Today" : service.selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                            .font(.system(size: 11, weight: .bold))
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                if service.selectedEvents.isEmpty && (!service.isSelectedDayToday || service.reminders.isEmpty) {
                                    Text(service.isSelectedDayToday ? "Nothing scheduled today." : "Nothing scheduled.")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.secondaryText)
                                }
                                ForEach(service.selectedEvents) { event in
                                    eventRow(event)
                                }
                                if service.isSelectedDayToday, !service.reminders.isEmpty {
                                    Text("Reminders")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Theme.secondaryText)
                                        .padding(.top, 4)
                                    ForEach(service.reminders) { reminder in
                                        Label(reminder.title, systemImage: "circle")
                                            .font(.system(size: 11))
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .scrollIndicators(.never)
                    }
                }
            }
        }
    }

    private func eventRow(_ event: EventSnapshot) -> some View {
        let ended = event.end <= service.now
        let ongoing = event.start <= service.now && !ended
        return HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(ongoing ? Color.orange : Color.blue)
                .frame(width: 4, height: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                Text(event.isAllDay ? "All day" : "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 4)
            if let joinURL = event.joinURL, !ended {
                JoinButton(url: joinURL)
            }
        }
        .opacity(ended ? 0.45 : 1)
        .accessibilityElement(children: .contain)
    }
}

/// A month of days: today in red, the selected day highlighted, a dot under days with events.
private struct MonthView: View {
    @ObservedObject var service: CalendarService

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text(service.displayedMonth.formatted(.dateTime.month(.wide).year()))
                    .font(.system(size: 11, weight: .bold))
                Spacer()
                IconButton(symbol: "chevron.left", label: "Previous month") { service.showMonth(offset: -1) }
                IconButton(symbol: "circle.fill", label: "This month", size: 5) { service.showMonth(offset: 0) }
                IconButton(symbol: "chevron.right", label: "Next month") { service.showMonth(offset: 1) }
            }
            LazyVGrid(columns: columns, spacing: 2) {
                ForEach(Array(MonthGrid.weekdayInitials().enumerated()), id: \.offset) { _, initial in
                    Text(initial)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.secondaryText)
                }
                ForEach(Array(MonthGrid.cells(for: service.displayedMonth).enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 20)
                    }
                }
            }
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let calendar = Calendar.current
        let isToday = calendar.isDate(day, inSameDayAs: service.now)
        let isSelected = calendar.isDate(day, inSameDayAs: service.selectedDay)
        return Button {
            service.select(day: day)
        } label: {
            Text("\(calendar.component(.day, from: day))")
                .font(.system(size: 11, weight: isToday || isSelected ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(isSelected && !isToday ? Color.black : Color.white)
                .frame(width: 20, height: 20)
                .background(
                    Circle().fill(isToday ? Color.red : isSelected ? Color.white.opacity(0.9) : Color.clear)
                )
                .overlay(alignment: .bottom) {
                    if service.eventDays.contains(calendar.startOfDay(for: day)) {
                        Circle().fill(Theme.accent).frame(width: 3, height: 3).offset(y: 3)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
