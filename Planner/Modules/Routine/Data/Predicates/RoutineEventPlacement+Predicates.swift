//
//  RoutineEventPlacement+Predicates.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import SwiftUI

extension RoutineEventPlacement {
    /// Every placement within the weekday's routine.
    /// Note: Includes series that no longer appear on the weekday. Filter in memory with `RoutineEventItem`.
    static func placements(
        for weekday: Weekday
    ) -> Predicate<RoutineEventPlacement> {
        let weekdayRawValue = weekday.rawValue

        return #Predicate<RoutineEventPlacement> {
            $0.weekdayRawValue == weekdayRawValue
        }
    }
}
