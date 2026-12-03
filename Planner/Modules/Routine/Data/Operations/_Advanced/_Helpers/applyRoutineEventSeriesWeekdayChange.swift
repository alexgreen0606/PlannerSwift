//
//  applyRoutineEventSeriesWeekdayChange.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation
import SwiftData

extension ModelContext {
    /// Handles the side effects of a series' weekdays changing as of today.
    /// The series' active version must already hold the new weekdays.
    ///
    /// - Added weekdays: The series is positioned near its source siblings within each routine.
    /// - Removed weekdays: Upcoming occurrences on those weekdays are deleted.
    @MainActor
    func applyRoutineEventSeriesWeekdayChange(
        _ series: RoutineEventSeries,
        from previousWeekdays: Set<Weekday>,
        sourceSortedItems: [RoutineEventItem],
        todaystamp: String
    ) -> /// External identifiers of calendar events the deleted occurrences were converted into.
        Set<String>
    {
        let weekdays = series.weekdays(on: todaystamp)

        // MARK: Position the series within added weekdays.

        for weekday in weekdays.subtracting(previousWeekdays) {
            let destinationSortedItems = getSortedRoutineEventItems(
                for: weekday,
                todaystamp: todaystamp
            ).filter { $0.id != series.stableId }

            // Place near its source siblings. Defaults to the top of the routine.
            let targetIndex =
                generateNeighborIndex(
                    near: series.stableId,
                    in: sourceSortedItems.map(\.id)
                ) { id in
                    destinationSortedItems.firstIndex { $0.id == id }
                } ?? 0

            let sortDate = SortDateGenerator.routineEventItemSortDate(
                at: targetIndex,
                in: destinationSortedItems
            )

            // Note: A placement is left behind when a weekday is removed. Reuse it.
            if let placement = series.placement(for: weekday) {
                placement.move(to: sortDate)
            } else {
                _ = RoutineEventPlacement(
                    series: series,
                    weekday: weekday,
                    sortDate: sortDate
                )
            }
        }

        // MARK: Delete upcoming occurrences of removed weekdays.

        let removedWeekdays = previousWeekdays.subtracting(weekdays)

        guard !removedWeekdays.isEmpty else { return [] }

        return deleteUpcomingRoutineEventPlannerStates(
            for: series,
            on: removedWeekdays,
            todaystamp: todaystamp
        )
    }

    // Note: Don't save the context.
    // This is only ever called as part of a larger pipeline.
}
