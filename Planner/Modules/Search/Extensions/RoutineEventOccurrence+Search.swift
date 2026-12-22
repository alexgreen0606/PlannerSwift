//
//  RoutineEventOccurrence+Search.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import Foundation

nonisolated extension RoutineEventOccurrence {
    /// Note: Searches include completed occurrences.
    func searchQueryScore(_ query: PlannerSearchQuery) -> Double? {
        // Routine events aren't calendar events. Exclude when filtering by calendar.
        guard query.calendarIds.isEmpty else { return nil }

        if query.text.isEmpty {
            return 1.0
        }

        var score = 0.0

        if let titleScore = query.score(for: title) {
            score += titleScore
        }

        if let location, let locationScore = query.score(for: location.name) {
            score += locationScore
        }

        return score != 0.0 ? score : nil
    }
}
