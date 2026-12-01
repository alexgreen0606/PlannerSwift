//
//  PlannerPreviewItems.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

/// The raw, unfiltered items of a planner's day.
struct PlannerPreviewItems {
    /// Birthday calendar events, sorted by title.
    let sortedBirthdayItems: [PlannerBirthdayItem]
    /// All-day and multi-day calendar events, sorted by title.
    let sortedChipItems: [PlannerItem]
    /// Timed calendar events that start on this day, paired with their state and sorted by sortDate.
    let sortedEkEventItems: [PlannerItem]
    /// Planner-owned events, sorted by sortDate.
    let sortedPlannerEvents: [PlannerEvent]
    /// Routine event occurrences (placed and unplaced), sorted by `isOrderedBefore`.
    let sortedRoutineEventItems: [PlannerItem]
}

// MARK: - Extension Helpers

extension PlannerPreviewItems {
    /// Orders items by sortDate. Unplaced routine occurrences all share the end-of-day sortDate,
    /// so ties fall back to their position in the weekday's routine.
    static func isOrderedBefore(_ lhs: PlannerItem, _ rhs: PlannerItem) -> Bool {
        if lhs.sortDate != rhs.sortDate {
            return lhs.sortDate < rhs.sortDate
        }

        let lhsPlacement = lhs.routineEventOccurrence?.routinePlacement?.sortDate
        let rhsPlacement = rhs.routineEventOccurrence?.routinePlacement?.sortDate

        guard let lhsPlacement, let rhsPlacement else {
            return lhsPlacement == nil && rhsPlacement != nil
        }

        return lhsPlacement < rhsPlacement
    }
}
