//
//  CalendarMonthLayout.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import Foundation

struct CalendarMonthLayout {
    let weeks: [CalendarWeekLayout]
    /// Unique per build, so a new layout can be detected without comparing its contents.
    let id = UUID()
    /// False while the month's first EventKit fetch is still running, so its events are missing.
    var isComplete = true

    func week(_ index: Int) -> CalendarWeekLayout {
        weeks.indices.contains(index) ? weeks[index] : .empty
    }
}
