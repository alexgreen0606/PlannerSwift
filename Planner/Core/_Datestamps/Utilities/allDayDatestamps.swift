//
//  allDayDatestamps.swift
//  Planner
//
//  Created by Alex Green on 8/3/26.
//

import Foundation

/// The days an all-day event covers, in its own time zone (all-day events float).
nonisolated func allDayDatestamps(
    startDate: Date,
    endDate: Date,
    timeZoneId: String?
) -> Set<String> {
    guard
        let timeZone = TimeZone(
            identifier: timeZoneId ?? TimeZone.current.identifier
        )
    else {
        return []
    }

    // Note: Steps through the days with a calendar rather than a date formatter, since this runs
    // for every all-day event in a calendar month.
    var calendar = Calendar.gregorian
    calendar.timeZone = timeZone

    var current = calendar.startOfDay(for: startDate)
    let end = calendar.startOfDay(for: endDate)

    var datestamps: Set<String> = []

    while current <= end {
        if let datestamp = calendar.dateComponents(
            [.year, .month, .day],
            from: current
        ).datestamp {
            datestamps.insert(datestamp)
        }

        guard let next = calendar.date(byAdding: .day, value: 1, to: current)
        else { break }

        current = next
    }

    return datestamps
}
