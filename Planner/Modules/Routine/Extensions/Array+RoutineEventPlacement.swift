//
//  Array+RoutineEventPlacement.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation

extension Array where Element == RoutineEventPlacement {
    /// Converts sorted placements into the weekday's visible routine items.
    /// Skips series that don't appear on the weekday today, and duplicated placements.
    @MainActor
    func routineEventItems(
        for weekday: Weekday,
        todaystamp: String
    ) -> [RoutineEventItem] {
        var seenIds: Set<UUID> = []

        return compactMap { placement in
            guard let series = placement.series,
                seenIds.insert(series.stableId).inserted
            else {
                return nil
            }

            return RoutineEventItem(
                series: series,
                weekday: weekday,
                todaystamp: todaystamp
            )
        }
    }
}
