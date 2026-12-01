//
//  RoutineEventPlacement.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftData

/// The position of a routine event series within one weekday's routine.
///
/// Placements are not versioned. Whether the series appears on the weekday is decided by
/// `RoutineEventVersion.weekdayRawValues`, so a placement may outlive its weekday's membership
/// (and is reused, with its old position, if the weekday is added back).
@Model
final class RoutineEventPlacement {
    #Index<RoutineEventPlacement>([\.weekdayRawValue])

    /// Note: This is required by SwiftData limitations. Query by enums is currently not supported.
    var weekdayRawValue: String = ""

    /// Controlled by drag-and-drop within the weekday's routine.
    var sortDate: Date = Date.now

    /// Changes only when the series is deliberately positioned (created, dragged, or added to the
    /// weekday), never when sort dates are respaced. Planner states compare it against
    /// `RoutineEventPlannerState.placementMoveId` to follow routine moves.
    ///
    /// Note: Set through `move(to:)`.
    var moveId: UUID = UUID()

    // MARK: Parent
    var series: RoutineEventSeries?

    init(
        series: RoutineEventSeries,
        weekday: Weekday,
        sortDate: Date
    ) {
        self.weekdayRawValue = weekday.rawValue
        self.sortDate = sortDate

        self.series = series
        series.placements.safeAppend(self)
    }
}

// MARK: - Extension Helpers

extension RoutineEventPlacement {
    /// Deliberately positions the series within the weekday's routine.
    /// Upcoming planners place their occurrences of the series again.
    ///
    /// Note: Respacing sort dates should set `sortDate` directly, so planners are unaffected.
    func move(to sortDate: Date) {
        self.sortDate = sortDate
        moveId = UUID()
    }
}
