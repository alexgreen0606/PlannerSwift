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

    @EnvironmentObject private var plannerService: PlannerService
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
            .onChange(of: plannerService.calendarScrollToCurrentWeekCount, initial: true) {
                _,
                _ in
                scrollToCurrentWeek(proxy: proxy)
            }
        }
        .background(Color.appBackground.ignoresSafeArea())
    }

    // MARK: - Functions

    /// Scrolls so the week containing today sits just under the header bar.
    private func scrollToCurrentWeek(proxy: ScrollViewProxy) {
        proxy.scrollTo(currentWeekID, anchor: .top)
    }

    /// The week row in the current month that contains today, or the month's first week.
    private var currentWeekID: CalendarWeekID {
        let todayIndex = calendarDatestamps(for: 0).firstIndex(of: todayService.todaystamp)
        return CalendarWeekID(monthOffset: 0, week: (todayIndex ?? 0) / 7)
    }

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
