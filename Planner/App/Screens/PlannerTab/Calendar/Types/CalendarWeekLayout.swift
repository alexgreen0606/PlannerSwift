//
//  CalendarWeekLayout.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

struct CalendarWeekLayout {
    /// Segments that fit within the visible lanes.
    let segments: [CalendarSegment]
    /// Count of items per column that didn't fit within the visible lanes.
    let remainingCounts: [Int]

    static let empty = CalendarWeekLayout(
        segments: [],
        remainingCounts: Array(repeating: 0, count: 7)
    )
}
