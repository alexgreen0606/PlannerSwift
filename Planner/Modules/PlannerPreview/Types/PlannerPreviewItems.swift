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
    /// Planner-owned events, sorted by `PlannerItem.isOrderedBefore`.
    let sortedPlannerEventItems: [PlannerItem]
    /// Routine event occurrences (placed and unplaced), sorted by `PlannerItem.isOrderedBefore`.
    let sortedRoutineEventItems: [PlannerItem]
}
