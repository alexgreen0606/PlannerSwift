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

    /// Deliberately positions the series within the weekday's routine.
    /// Upcoming planners place their occurrences of the series again.
    ///
    /// Note: Respacing sort dates should set `sortDate` directly, so planners are unaffected.
    func move(to sortDate: Date) {
        self.sortDate = sortDate
        moveId = UUID()
    }
}
