//
//  RoutineEventSheetContext.swift
//  Planner
//
//  Created by Alex Green on 5/15/26.
//

import Foundation

struct RoutineEventSheetContext: Identifiable {
    let series: RoutineEventSeries

    /// Matches the row's transition source (`RoutineEventItem.id`).
    var id: UUID {
        series.stableId
    }
}
