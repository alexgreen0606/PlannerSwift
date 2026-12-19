//
//  PlannerWeekHeader.swift
//  Planner
//
//  Created by Alex Green on 12/13/26.
//

import SwiftUI

/// The week of the day on screen, with that day circled, and how far away that day is.
/// Today's number is always the accent color, and so is its circle when it's the day on screen.
struct PlannerWeekHeaderView: View {
    private let datestamp: String
    private let animation: Animation = .smooth(duration: 0.3)
    private let selectDay: (String) -> Void

    /// - Parameters:
    ///   - selectDay: Called with the datestamp of a tapped day.
    init(
        datestamp: String,
        selectDay: @escaping (String) -> Void
    ) {
        self.datestamp = datestamp
        self.selectDay = selectDay
        _displayedDatestamp = State(initialValue: datestamp)
    }

    /// The day the header shows. Follows `datestamp` inside an animation, after `isForward` is set,
    /// so the week slides in from the side the user swiped toward.
    @State private var displayedDatestamp: String

    /// Whether the last change moved to a later day.
    @State private var isForward = true

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @EnvironmentObject private var todayService: TodayService

    @Namespace private var indicatorNamespace

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 0),
        count: 7
    )

    private let INDICATOR_SIZE: CGFloat = 32

    // MARK: - Body

    private var weekDatestamps: [String] {
        weekDatestamps(containing: displayedDatestamp)
    }

    /// Slides the new week in from the side of the new day, and the old one out the other.
    private var slide: AnyTransition {
        .push(from: isForward ? .trailing : .leading)
    }

    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 0) {
                WeekdayHeaderColumnsView(columns: columns)

                ZStack {
                    weekRow
                        .id(weekDatestamps.first)
                        .transition(slide)
                }
            }

            countdown
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
        .onChange(of: datestamp) { oldDatestamp, newDatestamp in
            isForward = newDatestamp > oldDatestamp

            withAnimation(animation) {
                displayedDatestamp = newDatestamp
            }
        }
    }

    // MARK: - View Builders

    /// How far away the day is. Example: "Today", "Tomorrow", "4 days away", "Yesterday".
    /// Centered under the day on screen, and pushed inward when that would run past an edge.
    /// Note: Like the indicator, it slides between days of the same week,
    /// and rides along with its week when the week changes.
    private var countdown: some View {
        ZStack {
            CountdownLayout(
                columnPosition: CGFloat(weekDatestamps.firstIndex(of: displayedDatestamp) ?? 3),
                columnCount: columns.count,
                indicatorSize: INDICATOR_SIZE
            ) {
                Text(displayedDatestamp.countdown(todaystamp: todayService.todaystamp))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    // Note: Swaps the words instantly, so only the slide animates.
                    .contentTransition(.identity)
            }
            .frame(maxWidth: .infinity)
            .id(weekDatestamps.first)
            .transition(slide)
        }
    }

    private var weekRow: some View {
        LazyVGrid(columns: columns, spacing: 0) {
            ForEach(weekDatestamps, id: \.self) {
                dayNumber($0)
            }
        }
    }

    private func dayNumber(_ day: String) -> some View {
        let isSelected = day == displayedDatestamp
        let isToday = day == todayService.todaystamp

        return Text(String(day.dayDigit ?? 0))
            .fontWeight(.black)
            .fontDesign(.rounded)
            .foregroundStyle(
                numberColor(isSelected: isSelected, isToday: isToday, day: day)
            )
            .frame(width: INDICATOR_SIZE, height: INDICATOR_SIZE)
            .background {
                if isSelected {
                    // Note: Matched per week, so the circle slides between days of the same week,
                    // and rides along with its week when the week changes.
                    Circle()
                        .fill(isToday ? accentColor.swiftUiColor : Color.label)
                        .matchedGeometryEffect(
                            id: weekDatestamps.first,
                            in: indicatorNamespace
                        )
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture {
                selectDay(day)
            }
    }

    // MARK: - Functions

    private func numberColor(isSelected: Bool, isToday: Bool, day: String) -> Color {
        if isSelected { return Color.inverseLabel }
        if isToday { return accentColor.swiftUiColor }

        return day.isWeekend ? Color.secondary : Color.label
    }

    /// The Sunday-to-Saturday week containing the datestamp, matching the calendar's columns.
    private func weekDatestamps(containing datestamp: String) -> [String] {
        let calendar = Calendar.gregorian

        guard let components = datestamp.dateComponents,
            let date = calendar.date(from: components)
        else { return [datestamp] }

        // Note: 1 is Sunday.
        let daysFromSunday = calendar.component(.weekday, from: date) - 1

        return (0..<7).compactMap { day in
            calendar.date(byAdding: .day, value: day - daysFromSunday, to: date)
                .flatMap { calendar.dateComponents([.year, .month, .day], from: $0).datestamp }
        }
    }
}

// MARK: - Countdown Layout

/// Places each subview centered under one of `columnCount` equal columns,
/// clamped so it never runs past the outer edges of the first and last day's indicator.
/// Note: The column position is animated by the layout itself, so the subview's center
/// follows the indicator frame by frame on the same curve, whatever its width.
private struct CountdownLayout: SwiftUI.Layout {
    var columnPosition: CGFloat
    let columnCount: Int
    let indicatorSize: CGFloat

    var animatableData: CGFloat {
        get { columnPosition }
        set { columnPosition = newValue }
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: LayoutSubviews,
        cache: inout ()
    ) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? sizes.map { $0.width }.max() ?? 0
        let height = sizes.map { $0.height }.max() ?? 0

        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: LayoutSubviews,
        cache: inout ()
    ) {
        let columnWidth = bounds.width / CGFloat(max(columnCount, 1))
        let columnCenter = bounds.minX + columnWidth * (columnPosition + 0.5)

        // Note: Lines the text up with the circle's edge on Sunday and Saturday,
        // so it never sits flush against the screen.
        let edgeInset = max((columnWidth - indicatorSize) / 2, 0)
        let minX = bounds.minX + edgeInset
        let maxX = bounds.maxX - edgeInset

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let centeredX = columnCenter - size.width / 2
            let x = min(max(centeredX, minX), max(maxX - size.width, minX))

            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
        }
    }
}
