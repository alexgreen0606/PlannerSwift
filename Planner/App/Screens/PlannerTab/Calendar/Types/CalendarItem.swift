//
//  CalendarItem.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import EventKit
import Foundation

/// Something displayed on the calendar. It may cover one or many days.
struct CalendarItem: Identifiable {
    enum Kind {
        case trip(Trip)
        case birthday(PlannerBirthdayItem)
        case ekEvent(EKEvent)
        case plannerEvent(PlannerEvent)
        /// Only customized occurrences are shown on the calendar.
        case routineEvent(RoutineEventOccurrence)
    }

    /// Display priority. Lower values claim lanes first.
    enum Priority: Int, Comparable {
        case trip = 0
        case birthday
        /// All-day calendar events and calendar events that span multiple days.
        case allDay
        case timedCalendar
        case timedUnique
        case untimedUnique
        case timedRoutine
        case untimedRoutine

        static func < (lhs: Priority, rhs: Priority) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    let id: CalendarItemID
    let kind: Kind
    let title: String
    let priority: Priority
    let isCompleted: Bool
    /// Secondary ordering within a priority.
    let sortDate: Date?
    /// True when the item covers more than one day (across the whole grid, not just one week).
    var spansMultipleDays = false
}
