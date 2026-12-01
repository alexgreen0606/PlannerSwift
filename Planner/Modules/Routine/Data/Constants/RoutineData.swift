//
//  RoutineData.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation
import SwiftDate

enum RoutineData {
    /// The day that routine placement sort dates and routine wall-clock times are generated on.
    /// Only the time of day is meaningful.
    static let BASE_START_OF_DAY: DateInRegion =
        DateInRegion("2000-06-06", region: .UTC)!.dateAtStartOf(.day)
}
