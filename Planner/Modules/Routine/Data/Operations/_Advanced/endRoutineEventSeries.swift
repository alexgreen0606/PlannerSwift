//
//  endRoutineEventSeries.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import EventKit
import SwiftData
import SwiftDate

extension ModelContext {
    /// Removes each series from the weekday's routine as of today.
    /// A series that only appears on the weekday is ended everywhere.
    @MainActor
    func removeRoutineEventSeries(
        _ seriesList: [RoutineEventSeries],
        from weekday: Weekday,
        todayStartOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) {
        let todaystamp = todayStartOfDay.datestamp
        var externalCalendarIds: Set<String> = []

        for series in seriesList {
            let previousWeekdays = series.weekdays(on: todaystamp)

            guard previousWeekdays.contains(weekday) else { continue }

            guard previousWeekdays.count > 1,
                let version = series.editableVersion(on: todaystamp)
            else {
                externalCalendarIds.formUnion(
                    endRoutineEventSeriesVersions(
                        series,
                        todaystamp: todaystamp
                    )
                )
                continue
            }

            version.weekdays = previousWeekdays.subtracting([weekday])

            externalCalendarIds.formUnion(
                applyRoutineEventSeriesWeekdayChange(
                    series,
                    from: previousWeekdays,
                    sourceSortedItems: [],
                    todaystamp: todaystamp
                )
            )
        }

        deleteConvertedRoutineCalendarEvents(
            externalIds: externalCalendarIds,
            todayStartOfDay: todayStartOfDay,
            ekEventStore: ekEventStore
        )

        safeSave("removeRoutineEventSeries")
    }

    /// Ends each series everywhere as of today. Past planners keep showing them.
    @MainActor
    func endRoutineEventSeries(
        _ seriesList: [RoutineEventSeries],
        todayStartOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) {
        let todaystamp = todayStartOfDay.datestamp
        var externalCalendarIds: Set<String> = []

        for series in seriesList {
            externalCalendarIds.formUnion(
                endRoutineEventSeriesVersions(
                    series,
                    todaystamp: todaystamp
                )
            )
        }

        deleteConvertedRoutineCalendarEvents(
            externalIds: externalCalendarIds,
            todayStartOfDay: todayStartOfDay,
            ekEventStore: ekEventStore
        )

        safeSave("endRoutineEventSeries")
    }
}
