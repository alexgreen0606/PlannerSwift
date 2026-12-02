//
//  ModelContext+Flagging.swift
//  Planner
//
//  Created by Alex Green on 11/9/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

extension ModelContext {
    @MainActor
    func carryOverPastFlaggedPlannerEvents(
        todayService: TodayService
    ) {
        let todaystamp = todayService.todaystamp
        let todayStartOfDay = todayService.todayStartOfDay
        let sortedCarriedEvents = getSortedCarryOverEvents(
            todayStartOfDay: todayStartOfDay
        )

        let sortedListEvents = getSortedListEvents(on: todayStartOfDay)

        // Place the events together at the top of today, keeping their original order.
        let sortDates = SortDateGenerator.plannerEventSortDates(
            count: sortedCarriedEvents.count,
            at: 0,
            in: sortedListEvents,
            startOfDay: todayStartOfDay
        )

        for (plannerEvent, sortDate) in zip(sortedCarriedEvents, sortDates) {
            plannerEvent.time = nil
            plannerEvent.datestamp = todaystamp
            plannerEvent.sortDate = sortDate
        }

        carryOverPastFlaggedRoutineEventPlannerStates(
            todayStartOfDay: todayStartOfDay,
            topSortDate: sortDates.first ?? sortedListEvents.first?.sortDate
        )

        safeSave("ModelContext+flagging carryOverPastFlaggedPlannerEvents")
    }

    // MARK: - READ

    func getSortedCarryOverEvents(todayStartOfDay: DateInRegion)
        -> [PlannerEvent]
    {
        do {
            return try fetch(
                FetchDescriptor<PlannerEvent>(
                    predicate: PlannerEvent.carryOverEvents(
                        todayStartOfDay: todayStartOfDay
                    ),
                    sortBy: [
                        SortDescriptor(\PlannerEvent.sortDate)
                    ],
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+flagging getSortedCarryOverEvents: \(error)"
            )
        }

        return []
    }
}
