//
//  getSortedPossibleDatestamps.swift
//  Planner
//
//  Created by Alex Green on 3/1/26.
//

import Foundation
import SwiftDate

/// Gets all possible datestamps an event can land in.
/// Example: An event could be nighttime in Los Angeles and morning the next day in Rome.
nonisolated func getSortedPossibleDatestamps(
    for date: Date,
    ending: Date? = nil
) -> [String] {
    var current = date.in(region: earliestRegion).dateAtStartOf(.day)
    let end = (ending ?? date).in(region: latestRegion).dateAtEndOf(.day)

    var datestamps: Set<String> = [current.datestamp, end.datestamp]

    while current <= end {
        datestamps.insert(current.datestamp)
        current = current + 1.days
    }

    return datestamps.sorted()
}

// MARK: - Helpers Variables

/// The earliest time zone on Earth (UTC-12).
nonisolated private var earliestRegion: Region {
    Region(
        calendar: Calendar.gregorian,
        zone: TimeZone(secondsFromGMT: -12 * 3600)!,
        locale: Locales.english
    )
}

/// The latest time zone on Earth (UTC+14).
nonisolated private var latestRegion: Region {
    Region(
        calendar: Calendar.gregorian,
        zone: TimeZone(secondsFromGMT: 14 * 3600)!,
        locale: Locales.english
    )
}
