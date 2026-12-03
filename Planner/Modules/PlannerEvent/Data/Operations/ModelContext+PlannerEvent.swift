//
//  ModelContext+PlannerEvent.swift
//  Planner
//
//  Created by Alex Green on 3/8/26.
//

import Foundation
import SwiftData
import SwiftDate

extension ModelContext {
    /// Drops the event's positions in planners it left, so planners it moved into place it at their
    /// top when they load. Also carries flagged, incomplete, past events into today.
    /// Note: All-day events can be skipped. This will be called if they are ever turned into timed events.
    @MainActor
    func ensureValidPlannerEventPosition(
        for plannerEvent: PlannerEvent,
        todayStartOfDay: DateInRegion,
        settings: Settings
    ) -> /// The datestamps the event is now in.
        Set<String>
    {
        // Carry flagged, incomplete, past events into today.
        if plannerEvent.isFlagged,
            !plannerEvent.isCompleted
        {
            let todaystamp = todayStartOfDay.datestamp

            if let time = plannerEvent.time {
                if time < todayStartOfDay.date {
                    plannerEvent.time = nil
                    plannerEvent.datestamp = todaystamp
                }
            } else if let datestamp = plannerEvent.datestamp {
                if datestamp < todaystamp {
                    plannerEvent.time = nil
                    plannerEvent.datestamp = todaystamp
                }
            }
        }

        let datestamps = Set(
            getSortedPlannerStartOfDays(
                for: plannerEvent.time,
                datestamp: plannerEvent.datestamp,
                settings: settings
            ).map(\.datestamp)
        )

        plannerEvent.keepSortDates(in: datestamps)

        return datestamps
    }
}
