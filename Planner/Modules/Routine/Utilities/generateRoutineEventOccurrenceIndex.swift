//
//  generateRoutineEventOccurrenceIndex.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation

/// Finds a position for a routine event occurrence in its planner that places it as close as possible
/// to its routine siblings. Defaults to the bottom of the planner.
@MainActor
func generateRoutineEventOccurrenceIndex(
    near seriesId: UUID,
    /// The series IDs of the planner's generated occurrences, sorted by their weekday routine position.
    routineSortedSeriesIds: [UUID],
    /// The day the occurrence was generated on.
    originDatestamp: String,
    /// The planner's placed items. Should not contain the occurrence.
    in sortedItems: [PlannerItem]
) -> Int {
    func plannerIndex(of siblingSeriesId: UUID) -> Int? {
        sortedItems.firstIndex {
            guard let occurrence = $0.routineEventOccurrence else {
                return false
            }

            return occurrence.series.stableId == siblingSeriesId
                && occurrence.originDatestamp == originDatestamp
        }
    }

    guard
        let routineIndex = routineSortedSeriesIds.firstIndex(of: seriesId)
    else {
        return sortedItems.count
    }

    // Expand outward to find a sibling that has been placed in the planner.
    for distance in 1..<max(routineSortedSeriesIds.count, 1) {
        // Place below the upper sibling.
        let upperIndex = routineIndex - distance
        if upperIndex >= 0,
            let index = plannerIndex(of: routineSortedSeriesIds[upperIndex])
        {
            return index + 1
        }

        // Place above the lower sibling.
        let lowerIndex = routineIndex + distance
        if lowerIndex < routineSortedSeriesIds.count,
            let index = plannerIndex(of: routineSortedSeriesIds[lowerIndex])
        {
            return index
        }
    }

    return sortedItems.count
}
