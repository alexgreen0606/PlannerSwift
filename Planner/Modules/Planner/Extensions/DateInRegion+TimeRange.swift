//
//  DateInRegion+TimeRange.swift
//  Planner
//
//  Created by Alex Green on 6/8/26.
//

import Foundation
import SwiftDate

nonisolated extension DateInRegion {
    /// True when an event is in this day: it starts in the day, or (when an end time is given)
    /// overlaps it.
    func includes(startTime: Date, endTime: Date?)
        -> Bool
    {
        let dayStart = date
        let nextDayStart = (self + 1.days).date

        let startsInDay = startTime >= dayStart && startTime < nextDayStart

        guard let endTime else { return startsInDay }

        // Note: Checks the start too, since a zero-length event at the day's start doesn't overlap it.
        return startsInDay || (startTime < nextDayStart && endTime > dayStart)
    }
}
