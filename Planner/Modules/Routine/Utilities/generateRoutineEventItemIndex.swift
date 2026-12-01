//
//  generateRoutineEventItemIndex.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation

/// Finds a position for a series in another weekday's routine that places it as close as possible
/// to the siblings it had in its source routine. Defaults to the top of the routine.
@MainActor
func generateRoutineEventItemIndex(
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
