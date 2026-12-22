//
//  DateInRegion+Datestamp.swift
//  Planner
//
//  Created by Alex Green on 3/26/26.
//

import Foundation
import SwiftDate

nonisolated extension DateInRegion {
    /// Example: "2000-06-06"
    ///
    /// Note: Always Gregorian with Latin digits, whatever the region's calendar and locale.
    var datestamp: String {
        var calendar = Calendar.gregorian
        calendar.timeZone = region.timeZone

        // Note: Never nil, since the year, month and day are always requested.
        return calendar.dateComponents([.year, .month, .day], from: date).datestamp ?? ""
    }
}
