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

            let targetIndex = generateRoutineEventItemIndex(
                near: series.stableId,
                from: sourceSortedItems,
                to: destinationSortedItems
            )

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

// MARK: - Helpers

/// Finds a position for a series in another weekday's routine that places it as close as possible
/// to the siblings it had in its source routine. Defaults to the top of the routine.
@MainActor
private func generateRoutineEventItemIndex(
    near seriesId: UUID,
    /// The items of the routine where the series was edited.
    from sourceSortedItems: [RoutineEventItem],
    /// The items of the routine where the series is being placed. Should not contain the series.
    to destinationSortedItems: [RoutineEventItem]
) -> Int {
    guard
        let sourceIndex = sourceSortedItems.firstIndex(where: {
            $0.id == seriesId
        })
    else {
        return 0
    }

    // Expand outward to find a neighbor that exists in the destination.
    for distance in 1..<max(sourceSortedItems.count, 1) {
        // Place below the upper neighbor.
        let upperIndex = sourceIndex - distance
        if upperIndex >= 0,
            let destinationIndex = destinationSortedItems.firstIndex(where: {
                $0.id == sourceSortedItems[upperIndex].id
            })
        {
            return destinationIndex + 1
        }

        // Place above the lower neighbor.
        let lowerIndex = sourceIndex + distance
        if lowerIndex < sourceSortedItems.count,
            let destinationIndex = destinationSortedItems.firstIndex(where: {
                $0.id == sourceSortedItems[lowerIndex].id
            })
        {
            return destinationIndex
        }
    }

    return 0
}
