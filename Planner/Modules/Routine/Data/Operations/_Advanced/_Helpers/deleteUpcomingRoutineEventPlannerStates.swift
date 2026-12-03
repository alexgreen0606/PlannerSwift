//
//  deleteUpcomingRoutineEventPlannerStates.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import EventKit
import SwiftData
import SwiftDate

extension ModelContext {
    /// Deletes the series' planner states from today onward, so today's and future planners stop
    /// showing them. Past states are kept.
    @MainActor
    func deleteUpcomingRoutineEventPlannerStates(
        for series: RoutineEventSeries,
        /// Limits the deletion to occurrences that originated on these weekdays. Nil deletes all.
        on weekdays: Set<Weekday>? = nil,
        todaystamp: String
    )
        -> /// External identifiers of calendar events the deleted occurrences were converted into.
        Set<String>
    {
        var externalCalendarIds: Set<String> = []

        for state in series.safePlannerStates {
            guard state.originDatestamp >= todaystamp else { continue }

            if let weekdays {
                guard
                    let weekday = Weekday.forDatestamp(state.originDatestamp),
                    weekdays.contains(weekday)
                else { continue }
            }

            if let externalIdentifier = state.ekEventExternalIdentifier {
                externalCalendarIds.insert(externalIdentifier)
            }

            delete(state)
        }

        return externalCalendarIds
    }

    /// Deletes the calendar events that routine occurrences were converted into, from today onward.
    @MainActor
    func deleteConvertedRoutineCalendarEvents(
        externalIds: Set<String>,
        todayStartOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) {
        guard !externalIds.isEmpty else { return }

        _ = ekEventStore.attemptDeleteEvents(
            externalIdentifiers: externalIds,
            onOrAfter: todayStartOfDay.date
        )

        // Note: Don't save the context.
        // This is only ever called as part of a larger pipeline.
    }
}
