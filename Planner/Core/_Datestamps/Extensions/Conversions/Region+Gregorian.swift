//
//  Region+Gregorian.swift
//  Planner
//
//  Created by Alex Green on 12/20/26.
//

import Foundation
import SwiftDate

/// Regions on the Gregorian calendar.
///
/// Datestamps are Gregorian, so every region the app does date math in must be too. SwiftDate's
/// `.local` and `.UTC` use the device's calendar, which may be Buddhist, Japanese, Islamic, etc.
nonisolated extension Region {
    /// The device's time zone.
    static var gregorianLocal: Region {
        gregorian(zone: .autoupdatingCurrent)
    }

    /// Holds wall-clock times (ex: routine event times).
    static var gregorianUTC: Region {
        gregorian(zone: TimeZone(secondsFromGMT: 0) ?? .gmt)
    }

    static func gregorian(zone: TimeZone) -> Region {
        Region(calendar: Calendar.gregorian, zone: zone, locale: Locale.autoupdatingCurrent)
    }
}
