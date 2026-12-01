//
//  applyRoutineEventSeriesWeekdayChange.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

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

            let targetIndex = generateRoutineEventItemIndex(
                near: series.stableId,
                from: sourceSortedItems,
                to: destinationSortedItems
            )

            let sortDate = generateRoutineEventItemSortDate(
                at: targetIndex,
                in: destinationSortedItems
            )

            // Note: A placement is left behind when a weekday is removed. Reuse it.
            if let placement = series.placement(for: weekday) {
                placement.sortDate = sortDate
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
