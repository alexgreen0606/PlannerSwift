//
//  TestEnvironment+Routine.swift
//  PlannerTests
//

import Foundation
import SwiftData
import SwiftDate

@testable import Planner

extension TestEnvironment {

    // MARK: - Dates

    func weekday(daysFromToday days: Int) -> Weekday {
        Weekday.forDatestamp(datestamp(daysFromToday: days))!
    }

    /// A routine wall-clock time (stored in UTC on the routine base day).
    func routineTime(hour: Int, minute: Int = 0) -> Date {
        DateInRegion(
            year: 2000, month: 6, day: 6,
            hour: hour, minute: minute, second: 0,
            region: .UTC
        ).date
    }

    // MARK: - Factories

    /// Inserts a routine series with one version that started `startDaysFromToday` days from today.
    /// The series is positioned at the bottom of each of its weekdays' routines.
    @discardableResult
    func makeSeries(
        title: String,
        weekdays: Set<Weekday> = Set(Weekday.allCases),
        startDaysFromToday: Int = -30,
        time: Date? = nil
    ) -> RoutineEventSeries {
        let existingCount = (try? context.fetchCount(FetchDescriptor<RoutineEventSeries>())) ?? 0

        let series = RoutineEventSeries()
        context.insert(series)

        _ = RoutineEventVersion(
            series: series,
            title: title,
            notes: "",
            time: time,
            weekdays: weekdays,
            startDatestamp: datestamp(daysFromToday: startDaysFromToday)
        )

        // Each new series goes below the previous ones in the routine.
        let sortDate = RoutineData.BASE_START_OF_DAY.date
            .addingTimeInterval(Double(existingCount + 1) * 60 * 60)

        for weekday in weekdays {
            _ = RoutineEventPlacement(series: series, weekday: weekday, sortDate: sortDate)
        }

        return series
    }

    /// The occurrence the series generated in the planner `days` from today, with its stored state.
    func occurrence(
        of series: RoutineEventSeries,
        daysFromToday days: Int
    ) -> RoutineEventOccurrence {
        let originStartOfDay = todayStartOfDay + days.days

        return RoutineEventOccurrence(
            series: series,
            originDatestamp: originStartOfDay.datestamp,
            originStartOfDay: originStartOfDay,
            state: series.plannerState(on: originStartOfDay.datestamp)
        )
    }

    // MARK: - Planner Contents

    /// The routine event occurrences shown in the planner `days` from today, using the same queries
    /// and filtering as `PlannerRoutineEventLoaderView`.
    func routineOccurrences(
        daysFromToday days: Int,
        excludeRoutine: Bool = false
    ) -> [RoutineEventOccurrence] {
        let startOfDay = todayStartOfDay + days.days

        let versions = (try? context.fetch(
            FetchDescriptor<RoutineEventVersion>(
                predicate: RoutineEventVersion.versions(activeOn: startOfDay.datestamp)
            )
        )) ?? []

        let states = (try? context.fetch(
            FetchDescriptor<RoutineEventPlannerState>(
                predicate: RoutineEventPlannerState.plannerStates(on: startOfDay)
            )
        )) ?? []

        return versions.routineEventItems(
            states: states,
            startOfDay: startOfDay,
            excludeRoutine: excludeRoutine
        ).compactMap(\.routineEventOccurrence)
    }

    /// The titles of the routine events shown in the planner `days` from today.
    func routineTitles(daysFromToday days: Int, excludeRoutine: Bool = false) -> Set<String> {
        Set(routineOccurrences(daysFromToday: days, excludeRoutine: excludeRoutine).map(\.title))
    }

    /// All of the planner's list items (planner events and routine events), sorted like
    /// `PlannerItemContextLoaderView.mergeItems`.
    func sortedPlannerItems(daysFromToday days: Int) -> [PlannerItem] {
        let startOfDay = todayStartOfDay + days.days

        let events = listEvents(daysFromToday: days).map {
            PlannerItem(plannerEvent: $0, startOfDay: startOfDay)
        }
        let routine = routineOccurrences(daysFromToday: days).map {
            PlannerItem(routineEventOccurrence: $0, startOfDay: startOfDay)
        }

        return PlannerItem.plannerOrder(
            events + routine,
            startOfDay: startOfDay,
            todaystamp: todaystamp
        )
    }

    /// The planner's list items, in list order.
    func sortedPlannerItems(in planner: Planner) -> [PlannerItem] {
        let days = Int(
            (planner.startOfDay(settings: settings).date
                .timeIntervalSince(todayStartOfDay.date) / 86_400).rounded()
        )

        return sortedPlannerItems(daysFromToday: days)
    }

    /// Saves the positions of the planner `days` from today, as an edit that depends on them does.
    /// Note: Opening a planner doesn't write. It only shows the order this saves.
    func openPlanner(daysFromToday days: Int) {
        context.placePlannerItems(
            in: sortedPlannerItems(daysFromToday: days),
            startOfDay: todayStartOfDay + days.days,
            todaystamp: todaystamp
        )
        try? context.save()
    }

    /// The titles of the planner's items, in list order.
    func plannerOrder(daysFromToday days: Int) -> [String] {
        sortedPlannerItems(daysFromToday: days).map(\.title)
    }

    func allPlannerStates() -> [RoutineEventPlannerState] {
        (try? context.fetch(FetchDescriptor<RoutineEventPlannerState>())) ?? []
    }

    /// The weekday's routine as shown on the routine screen.
    func routineItems(for weekday: Weekday) -> [RoutineEventItem] {
        context.getSortedRoutineEventItems(for: weekday, todaystamp: todaystamp)
    }
}
