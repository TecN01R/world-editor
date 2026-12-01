import SwiftUI

// A timeline drawn as one (Kevin, 2026-11-24: "it should be a timeline"; 2026-11-30: "timelines
// are nice"): a rail with a point for each moment. It shows his world, it isn't navigation, so
// it's the app's own drawing (docs/stock-deviations.md). Changes and a page's History.

/// A row of a timeline: `content` beside the rail, which has a point (`mark`) at the
/// content's first line, or just runs past. The rail comes down from the row above
/// (`top`) and goes on to the row below (`bottom`).
struct TimelineRow<Content: View>: View {
    enum Mark { case none, point, start }
    var mark = Mark.none
    var top = true
    var bottom = true
    @ViewBuilder var content: Content
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 11
    @ScaledMetric(relativeTo: .subheadline) private var column: CGFloat = 20
    /// How far down the row its point sits, to the middle of the first line.
    @ScaledMetric(relativeTo: .subheadline) private var center: CGFloat = 20

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Group {
                switch mark {
                case .point: Circle().fill(.tint)
                case .start: Circle().strokeBorder(.tertiary, lineWidth: 2)
                case .none: Color.clear
                }
            }
            .frame(width: dot, height: dot)
            // Centred on the first line's lower-case letters.
            .alignmentGuide(.firstTextBaseline) { [lift = dot * 0.35] in $0[VerticalAlignment.center] + lift }
            .frame(width: column)
            VStack(alignment: .leading, spacing: 4) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, mark == .none ? 6 : 10)
        .background(alignment: .leading) {
            VStack(spacing: 0) {
                Rectangle().frame(width: 2, height: center).opacity(top ? 1 : 0)
                Rectangle().frame(width: 2).frame(maxHeight: .infinity).opacity(bottom ? 1 : 0)
            }
            .foregroundStyle(.tertiary)
            .frame(width: column)
        }
        .timelineInsets()
    }
}

extension View {
    /// A list of timeline rows: plain, and no taller a row than what it holds, so the rows touch.
    func timelineList() -> some View {
        listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
    }

    /// A timeline's rows touch, so the rail runs unbroken from point to point, on the sheet's
    /// own background: a row of its own colour was a lighter band on it (Kevin's screenshot of a
    /// page's History, 2026-12-01: "Background color ... inconsistency").
    func timelineInsets() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

/// "5 minutes ago" ("Current · 5 minutes ago" for the value a field holds), kept up
/// to date while it's on screen: a date, in the app's small label.
struct Ago: View {
    let date: Date
    var current = false

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let ago = date.formatted(.relative(presentation: .named, unitsStyle: .wide))
            Text(current ? "Current · \(ago)" : ago)
                .role(.label)
        }
    }
}
