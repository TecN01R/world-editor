import SwiftUI
import DesignTokens

/// A quiet line of the date where a day begins in the conversation (docs/design.md, Talk):
/// "Today", "Yesterday", or the day in full, centred, in the app's small label.
struct DayLine: View {
    let day: Date

    var body: some View {
        Text(Self.name(of: day))
            .role(.label)
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.gap)
            .accessibilityAddTraits(.isHeader)
    }

    private static func name(of day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        let sameYear = calendar.isDate(day, equalTo: .now, toGranularity: .year)
        return day.formatted(sameYear ? .dateTime.weekday(.wide).day().month(.wide) : .dateTime.day().month(.wide).year())
    }
}
