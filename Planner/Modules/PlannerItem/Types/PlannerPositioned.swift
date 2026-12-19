//
//  PlannerPositioned.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

import Foundation

/// A model that keeps its own drag-and-drop position in each planner it appears in.
///
/// Planners have their own time zones, so a timed item can appear in more than one planner. Each
/// planner gets its own sort date, keyed by the planner's datestamp. A planner without an entry
/// hasn't placed the item yet. It shows the item where it would place it, and places it on the first
/// edit that needs positions (see `PlannerItem.plannerOrder`, `ModelContext.placePlannerItems`).
protocol PlannerPositioned: AnyObject {
    /// The item's position in each planner, keyed by the planner's datestamp.
    var sortDates: [String: Date] { get set }
}

// MARK: - Extension Helpers

extension PlannerPositioned {
    /// The item's position in the planner. Nil when the planner hasn't placed the item yet.
    func sortDate(in datestamp: String) -> Date? {
        sortDates[datestamp]
    }

    /// The item's earliest position in any planner. Orders items gathered from several planners
    /// (ex: flagged items carried over from past planners).
    var earliestSortDate: Date? {
        sortDates.values.min()
    }

    func setSortDate(_ sortDate: Date, in datestamp: String) {
        sortDates[datestamp] = sortDate
    }

    /// Drops the positions of planners the item no longer appears in, so a planner it moves back
    /// into places it again.
    func keepSortDates(in datestamps: Set<String>) {
        let keptSortDates = sortDates.filter { datestamps.contains($0.key) }

        // Note: Avoids an unnecessary write (and CloudKit sync) when nothing changed.
        guard keptSortDates.count != sortDates.count else { return }

        sortDates = keptSortDates
    }
}
