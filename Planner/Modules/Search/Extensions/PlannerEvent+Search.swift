//
//  PlannerEvent+Search.swift
//  Planner
//
//  Created by Alex Green on 5/31/26.
//

import EventKit
import SwiftDate

extension PlannerEvent {
    /// Note: Searches include completed events.
    static func searchablePlannerEvents(
        within bounds: PlannerBounds
    ) -> Predicate<PlannerEvent> {
        let minDatestamp = bounds.minStartOfDay.datestamp
        let maxDatestamp = bounds.maxStartOfDay.datestamp
        let minDate = bounds.minStartOfDay.date
        let endOfBounds = bounds.endOfBounds

        return #Predicate<PlannerEvent> { plannerEvent in
            if plannerEvent.eKEventContext != nil {

                // Skip calendar events. These will be evaluated directly from the EKEventStore.
                return false

            } else if let time = plannerEvent.time {

                // Timed planner events that exist within the bounds.
                return time >= minDate && time < endOfBounds

            } else if let datestamp = plannerEvent.datestamp {

                // Untimed planner events that exist within the bounds.
                return datestamp >= minDatestamp && datestamp <= maxDatestamp

            } else {
                return false
            }
        }
    }

    /// Note: Planner events aren't calendar events, so they're excluded when filtering by calendar.
    func searchQueryScore(_ query: PlannerSearchQuery) -> Double? {
        guard query.calendarIds.isEmpty else { return nil }

        if query.text.isEmpty {
            // No search text. Include! (Searches include completed events.)
            return 1.0
        }

        var score = 0.0

        // Scan the title for a match.
        if let titleScore = query.score(for: title) {
            score += titleScore
        }

        // Scan the location for a match.
        if let location,
            let locationScore = query.score(for: location.name)
        {
            score += locationScore
        }

        // Nothing matches the search query. Exclude.
        return score != 0.0 ? score : nil
    }
}
