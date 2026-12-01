//
//  CalendarSegment.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

/// A run of consecutive columns within a single week that an item covers.
struct CalendarSegment: Identifiable {
    let item: CalendarItem
    let startColumn: Int
    let span: Int
    let lane: Int
    /// True when the item began on an earlier day (i.e. it wrapped onto this week).
    let isContinuation: Bool
    /// True when the item carries on past this run's last day (i.e. it wraps onto the next week).
    let continuesAfter: Bool

    struct ID: Hashable {
        let item: CalendarItemID
        let startColumn: Int
    }

    var id: ID {
        ID(item: item.id, startColumn: startColumn)
    }
}
