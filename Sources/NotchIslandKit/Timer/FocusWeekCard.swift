import Charts
import SwiftUI

/// Focus minutes for the last seven days, today highlighted, with today's total.
struct FocusWeekCard: View {
    @ObservedObject var service: PomodoroService

    var body: some View {
        let bars = service.lastWeek()
        Card {
            VStack(alignment: .leading, spacing: 6) {
                CardTitle(text: "This Week", symbol: "chart.bar.fill")
                Chart(bars) { bar in
                    BarMark(x: .value("Day", bar.day), y: .value("Minutes", bar.minutes))
                        .foregroundStyle(bar.isToday ? Color.orange : Color.orange.opacity(0.45))
                        .cornerRadius(3)
                }
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: bars.map(\.day)) { value in
                        AxisValueLabel {
                            Text(bars.first { $0.day == value.as(String.self) }?.label ?? "")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                Text(FocusHistory.summary(service.today))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(width: 230)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Focus this week")
        .accessibilityValue(bars.map { $0.label + " " + String($0.minutes) + " minutes" }.joined(separator: ", ")
            + ". " + FocusHistory.summary(service.today))
    }
}
