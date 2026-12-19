//
//  PlannerCalendar.swift
//  Planner
//
//  Created by Alex Green on 11/13/26.
//

import SwiftData
import SwiftDate
import SwiftUI

/// The calendar view of the Planner tab: a vertically scrolling list of weeks, grouped by month.
struct PlannerCalendarView: View {
    let settings: Settings
    let namespace: Namespace.ID

    private let monthOffsets = Array(
        -TodayService.PLANNER_MONTHS_BEHIND...TodayService.PLANNER_MONTHS_AHEAD
    )

    private let weekdayColumns = Array(
        repeating: GridItem(.flexible(), spacing: 0),
        count: 7
    )

    @EnvironmentObject private var plannerListService: PlannerListService
    @EnvironmentObject private var todayService: TodayService

    /// The month under the header bar.
    @State private var visibleMonthOffset = 0

    @State private var monthStore = CalendarMonthStore()

    // MARK: - Body

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(monthOffsets, id: \.self) { offset in
                        let datestamps = calendarDatestamps(for: offset)

                        CalendarMonthTitleView(datestamps: datestamps)

                        // Note: Each week is its own lazy row, so any week can be scrolled to
                        // directly. Month content is shared through `monthStore`.
                        ForEach(0..<(datestamps.count / 7), id: \.self) { week in
                            CalendarWeekView(
                                monthOffset: offset,
                                week: week,
                                datestamps: Array(datestamps[(week * 7)..<(week * 7 + 7)]),
                                store: monthStore,
                                settings: settings,
                                namespace: namespace
                            )
                            .id(CalendarWeekID(monthOffset: offset, week: week))
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.hard, for: .top)
            // Note: A bar rather than pinned section headers, so the header sits within the
            // scroll edge effect.
            .safeAreaBar(edge: .top) {
                CalendarMonthHeaderView(
                    monthstamp: monthstamp(for: visibleMonthOffset),
                    weekdayColumns: weekdayColumns
                )
            }
            .onScrollTargetVisibilityChange(
                idType: CalendarWeekID.self,
                threshold: 0.01
            ) { ids in
                guard let topmost = ids.map(\.monthOffset).min() else { return }
                visibleMonthOffset = topmost
            }
            .background {
                CalendarMonthLoaderHostView(
                    store: monthStore,
                    settings: settings
                )
            }
            .onChange(of: plannerListService.scrollToTodayCount, initial: true) {
                _,
                _ in
                scrollToCurrentWeek(proxy: proxy)
            }
            .onChange(of: plannerListService.calendarFocusDatestamp) { _, datestamp in
                guard let datestamp else { return }
                scrollToWeek(of: datestamp, proxy: proxy)
            }
            #if DEBUG
                .task {
                    guard DemoData.scene == .calendar else { return }
                    await runDemoScrollLoop(proxy: proxy)
                }
            #endif
        }
        .background(Color.appBackground.ignoresSafeArea())
    }

    // MARK: - Functions

    /// Scrolls so the week containing today sits just under the header bar.
    private func scrollToCurrentWeek(proxy: ScrollViewProxy) {
        proxy.scrollTo(currentWeekID, anchor: .top)
    }

    /// Scrolls so the week containing a day sits just under the header bar.
    /// Note: Not animated, since it runs under the planner cover.
    private func scrollToWeek(of datestamp: String, proxy: ScrollViewProxy) {
        guard let offset = monthOffset(of: datestamp),
            monthOffsets.contains(offset)
        else { return }

        let dayIndex = calendarDatestamps(for: offset).firstIndex(of: datestamp)
        proxy.scrollTo(
            CalendarWeekID(monthOffset: offset, week: (dayIndex ?? 0) / 7),
            anchor: .top
        )
    }

    /// Months from the current month to a day's month.
    private func monthOffset(of datestamp: String) -> Int? {
        func components(_ monthstamp: String) -> (year: Int, month: Int)? {
            let parts = monthstamp.split(separator: "-")
            guard parts.count >= 2, let year = Int(parts[0]), let month = Int(parts[1])
            else { return nil }
            return (year, month)
        }

        guard let current = components(todayService.todaystamp.monthstamp),
            let target = components(datestamp.monthstamp)
        else { return nil }

        return (target.year - current.year) * 12 + (target.month - current.month)
    }

    /// The week row in the current month that contains today, or the month's first week.
    private var currentWeekID: CalendarWeekID {
        let todayIndex = calendarDatestamps(for: 0).firstIndex(of: todayService.todaystamp)
        return CalendarWeekID(monthOffset: 0, week: (todayIndex ?? 0) / 7)
    }

    #if DEBUG
        /// Scrolls slowly through this month and next, then back, forever, for the calendar demo video.
        /// Note: Driven by the app rather than simulated drags, so it always returns to exactly where
        /// it started and the video loops seamlessly.
        private func runDemoScrollLoop(proxy: ScrollViewProxy) async {
            let endOfNextMonth = CalendarWeekID(monthOffset: 1, week: 1)

            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                withAnimation(.easeInOut(duration: 10)) {
                    proxy.scrollTo(endOfNextMonth, anchor: .top)
                }

                try? await Task.sleep(for: .seconds(12))
                withAnimation(.easeInOut(duration: 10)) {
                    scrollToCurrentWeek(proxy: proxy)
                }

                try? await Task.sleep(for: .seconds(10))
            }
        }
    #endif

    private func monthstamp(for offset: Int) -> String {
        CalendarDatestampCache.shared.monthstamp(for: offset)
    }

    private func calendarDatestamps(for offset: Int) -> [String?] {
        CalendarDatestampCache.shared.datestamps(
            forMonthstamp: monthstamp(for: offset)
        )
    }
}

// MARK: - Week ID

/// Identifies a week row as a scroll target.
private struct CalendarWeekID: Hashable {
    let monthOffset: Int
    let week: Int
}
