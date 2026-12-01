//
//  updateRoutineEventSeries.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import EventKit
import SwiftData
import SwiftDate

extension ModelContext {
    /// Saves the routine event form.
    @MainActor
    func updateRoutineEventSeries(
        _ series: RoutineEventSeries,
        with draft: DraftRoutineEventSeries,
        sourceSortedItems: [RoutineEventItem],
        todayStartOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) {
        guard !draft.weekdays.isEmpty else { return }

        let todaystamp = todayStartOfDay.datestamp
        let previousWeekdays = series.weekdays(on: todaystamp)

        draft.commit(to: series, todaystamp: todaystamp)

        let externalCalendarIds = applyRoutineEventSeriesWeekdayChange(
            series,
            from: previousWeekdays,
            sourceSortedItems: sourceSortedItems,
            todaystamp: todaystamp
        )

        deleteConvertedRoutineCalendarEvents(
            externalIds: externalCalendarIds,
            todayStartOfDay: todayStartOfDay,
            ekEventStore: ekEventStore
        )

        safeSave("updateRoutineEventSeries")
    }

    /// Replaces the weekdays of each series (ex: moving or duplicating events to other routines).
    @MainActor
    func setRoutineEventSeriesWeekdays(
        _ seriesList: [RoutineEventSeries],
        to weekdays: Set<Weekday>,
        sourceSortedItems: [RoutineEventItem],
        todayStartOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) {
        guard !weekdays.isEmpty else { return }

        let todaystamp = todayStartOfDay.datestamp
        var externalCalendarIds: Set<String> = []

        for series in seriesList {
            let previousWeekdays = series.weekdays(on: todaystamp)

            guard previousWeekdays != weekdays,
                let version = series.editableVersion(on: todaystamp)
            else { continue }

            version.weekdays = weekdays

            externalCalendarIds.formUnion(
                applyRoutineEventSeriesWeekdayChange(
                    series,
                    from: previousWeekdays,
                    sourceSortedItems: sourceSortedItems,
                    todaystamp: todaystamp
                )
            )
        }

        deleteConvertedRoutineCalendarEvents(
            externalIds: externalCalendarIds,
            todayStartOfDay: todayStartOfDay,
            ekEventStore: ekEventStore
        )

        safeSave("setRoutineEventSeriesWeekdays")
    }
}
