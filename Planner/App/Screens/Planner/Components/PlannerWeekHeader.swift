//
//  PlannerWeekHeader.swift
//  Planner
//
//  Created by Alex Green on 12/13/26.
//

import SwiftUI

/// The week of the day on screen, with that day circled, and how far away that day is.
/// Today's number is always the accent color, and so is its circle when it's the day on screen.
/// The weeks page horizontally: dragging to another week selects its first day.
struct PlannerWeekHeaderView: View {
    private let datestamp: String
    private let isScrollDisabled: Bool
    private let animation: Animation = .smooth(duration: 0.3)
    private let selectDay: (String) -> Void

    private let minDatestamp: String
    private let maxDatestamp: String

    /// Sunday of the week containing `minDatestamp`. Weeks are indexed from it.
    private let firstSunday: Date?
    private let weekCount: Int

    /// - Parameters:
    ///   - minDatestamp: The earliest day that can be selected.
    ///   - maxDatestamp: The latest day that can be selected.
    ///   - isScrollDisabled: Stops the weeks from paging, like the planner pager.
    ///   - selectDay: Called with the datestamp of a tapped day, or the first day of a week paged to.
    init(
        datestamp: String,
        minDatestamp: String,
        maxDatestamp: String,
        isScrollDisabled: Bool,
        selectDay: @escaping (String) -> Void
    ) {
        self.datestamp = datestamp
        self.minDatestamp = minDatestamp
        self.maxDatestamp = maxDatestamp
        self.isScrollDisabled = isScrollDisabled
        self.selectDay = selectDay

        let calendar = Calendar.gregorian
        let firstSunday = Self.sunday(of: minDatestamp, calendar: calendar)
        self.firstSunday = firstSunday

        if let firstSunday, let maxDate = Self.date(maxDatestamp, calendar: calendar) {
            let days = calendar.dateComponents([.day], from: firstSunday, to: maxDate).day ?? 0
            weekCount = max(days / 7 + 1, 1)
        } else {
            weekCount = 1
        }

        _displayedDatestamp = State(initialValue: datestamp)
        _scrolledWeek = State(
            initialValue: Self.weekIndex(of: datestamp, from: firstSunday, calendar: calendar)
        )
    }

    /// The day the header shows. Follows `datestamp` inside an animation.
    @State private var displayedDatestamp: String

    /// The week scrolled to, as an index from `firstSunday`.
    @State private var scrolledWeek: Int?

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @EnvironmentObject private var todayService: TodayService

    @Namespace private var indicatorNamespace

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 0),
        count: 7
    )

    private let INDICATOR_SIZE: CGFloat = 32

    private var displayedWeek: Int? {
        Self.weekIndex(of: displayedDatestamp, from: firstSunday, calendar: .gregorian)
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            WeekdayHeaderColumnsView(columns: columns)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<weekCount, id: \.self) { week in
                        weekPage(week)
                            .containerRelativeFrame(.horizontal)
                    }
                }
                .scrollTargetLayout()
            }
            // Note: A horizontal scroll view fills all the height offered. Sizes it to the weeks.
            .fixedSize(horizontal: false, vertical: true)
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $scrolledWeek)
            .scrollDisabled(isScrollDisabled)
            .onScrollPhaseChange { _, newPhase in
                guard newPhase == .idle else { return }
                selectScrolledWeek()
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
        .onChange(of: datestamp) { _, newDatestamp in
            withAnimation(animation) {
                displayedDatestamp = newDatestamp
                scrolledWeek = displayedWeek
            }
        }
    }

    // MARK: - View Builders

    /// One week's numbers, and the countdown under the day on screen when it's in this week.
    private func weekPage(_ week: Int) -> some View {
        let days = weekDatestamps(week)

        return VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(days, id: \.self) {
                    dayNumber($0, week: week)
                }
            }

            countdown(column: days.firstIndex(of: displayedDatestamp))
        }
    }

    /// How far away the day is. Example: "Today", "Tomorrow", "4 days away", "Yesterday".
    /// Centered under the day on screen, and pushed inward when that would run past an edge.
    /// Note: Scrolls with its week, so it's always under its day. Never animated: it appears under
    /// the new day right away. Kept (invisibly) on every week, so all pages are the same height.
    private func countdown(column: Int?) -> some View {
        CountdownLayout(
            columnPosition: CGFloat(column ?? 0),
            columnCount: columns.count,
            indicatorSize: INDICATOR_SIZE
        ) {
            Text(displayedDatestamp.countdown(todaystamp: todayService.todaystamp))
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.secondary)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(maxWidth: .infinity)
        .opacity(column == nil ? 0 : 1)
        .transaction { $0.animation = nil }
    }

    private func dayNumber(_ day: String, week: Int) -> some View {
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
                            id: week,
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

    /// Selects the first selectable day of the week the user paged to.
    /// Does nothing when the week already holds the day on screen (ex: after following the pager).
    private func selectScrolledWeek() {
        guard let scrolledWeek, scrolledWeek != displayedWeek else { return }

        let days = weekDatestamps(scrolledWeek)
        guard let firstDay = days.first(where: { $0 >= minDatestamp && $0 <= maxDatestamp })
        else {
            // Note: Nothing selectable in this week, so returns to the day on screen.
            withAnimation(animation) {
                self.scrolledWeek = displayedWeek
            }
            return
        }

        selectDay(firstDay)
    }

    private func numberColor(isSelected: Bool, isToday: Bool, day: String) -> Color {
        if isSelected { return Color.inverseLabel }
        if isToday { return accentColor.swiftUiColor }

        return day.isWeekend ? Color.secondary : Color.label
    }

    /// The Sunday-to-Saturday week at `week`, matching the calendar's columns.
    private func weekDatestamps(_ week: Int) -> [String] {
        let calendar = Calendar.gregorian
        guard let firstSunday else { return [displayedDatestamp] }

        return (0..<7).compactMap { day in
            calendar.date(byAdding: .day, value: week * 7 + day, to: firstSunday)
                .flatMap { calendar.dateComponents([.year, .month, .day], from: $0).datestamp }
        }
    }

    private static func date(_ datestamp: String, calendar: Calendar) -> Date? {
        datestamp.dateComponents.flatMap { calendar.date(from: $0) }
    }

    private static func sunday(of datestamp: String, calendar: Calendar) -> Date? {
        guard let date = date(datestamp, calendar: calendar) else { return nil }

        // Note: 1 is Sunday.
        let daysFromSunday = calendar.component(.weekday, from: date) - 1
        return calendar.date(byAdding: .day, value: -daysFromSunday, to: date)
    }

    private static func weekIndex(of datestamp: String, from firstSunday: Date?, calendar: Calendar)
        -> Int?
    {
        guard let firstSunday, let date = date(datestamp, calendar: calendar) else { return nil }

        let days = calendar.dateComponents([.day], from: firstSunday, to: date).day ?? 0
        return Int((Double(days) / 7).rounded(.down))
    }
}

// MARK: - Countdown Layout

/// Places each subview centered under one of `columnCount` equal columns,
/// clamped so it never runs past the outer edges of the first and last day's indicator.
private struct CountdownLayout: SwiftUI.Layout {
    let columnPosition: CGFloat
    let columnCount: Int
    let indicatorSize: CGFloat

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

        // Note: Lines the text up with the circle's edge on Sunday and Saturday,
        // so it never sits flush against the screen.
        let edgeInset = max((columnWidth - indicatorSize) / 2, 0)
        let minX = bounds.minX + edgeInset
        let maxX = bounds.maxX - edgeInset

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let centeredX = bounds.minX + columnWidth * (columnPosition + 0.5) - size.width / 2
            let x = min(max(centeredX, minX), max(maxX - size.width, minX))

            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
        }
    }
}
