//
//  PlannerBounds.swift
//  Planner
//
//  Created by Alex Green on 11/19/26.
//

import SwiftDate
import SwiftUI

nonisolated struct PlannerBounds {
    let minStartOfDay: DateInRegion
    let maxStartOfDay: DateInRegion

    var endOfBounds: Date {
        maxStartOfDay.dateByAdding(1, .day).date
    }

    func containsDatestamp(_ datestamp: String) -> Bool {
        datestamp >= minStartOfDay.datestamp
            && datestamp <= maxStartOfDay.datestamp
    }

}
