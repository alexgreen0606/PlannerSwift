//
//  CalendarItemID.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import SwiftData

/// A stable identity for anything displayed on the calendar.
enum CalendarItemID: Hashable {
    case trip(PersistentIdentifier)
    /// Planner events, routine events, and calendar events (including birthdays).
    case plannerItem(PlannerItemID)
}
