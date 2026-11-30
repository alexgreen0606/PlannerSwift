//
//  RoutineEventPlacement+.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation

extension RoutineEventPlacement {
    var weekday: Weekday? {
        Weekday(rawValue: weekdayRawValue)
    }
}
