//
//  CalendarDay.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import Foundation
import SwiftDate

/// A single planner day within the calendar grid, with its own 24-hour window.
struct CalendarDay {
    /// Index within the month grid (week * 7 + column).
    let gridIndex: Int
    let datestamp: String
    /// Start of the day in the planner's region.
    let start: Date
    /// Start of the next day in the planner's region.
    let end: Date
    /// The planner's region.
    let region: Region
    let planner: Planner?
}
