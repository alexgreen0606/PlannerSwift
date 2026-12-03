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
    func carryOverFlaggedEvents(
        todayService: TodayService,
        ekEventStore: EKEventStore
    ) {
        let todaystamp = todayService.todaystamp
        let todayStartOfDay = todayService.todayStartOfDay

        let carriedEvents = getCarryOverEvents(
            todayStartOfDay: todayStartOfDay
        )

        for plannerEvent in carriedEvents {
            plannerEvent.time = nil
            plannerEvent.datestamp = todaystamp
        }

        let carriedRoutineEventStates =
            carryOverFlaggedRoutineEventPlannerStates(
                todayStartOfDay: todayStartOfDay
            )

        // Note: Ordered by their old positions, so must be sorted before those are dropped.
        let carriedModels: [PlannerPositioned] =
            (carriedEvents + carriedRoutineEventStates).sorted {
                ($0.earliestSortDate ?? .distantFuture)
                    < ($1.earliestSortDate ?? .distantFuture)
            }

        for model in carriedModels {
            model.keepSortDates(in: [todaystamp])
        }

        // Place the items together at the top of today, keeping their original order.
        placeAtTop(
            carriedModels,
            on: todayStartOfDay,
            ekEventStore: ekEventStore
        )

        safeSave("ModelContext+flagging carryOverFlaggedEvents")
    }

    // MARK: - READ

    func getCarryOverEvents(todayStartOfDay: DateInRegion)
        -> [PlannerEvent]
    {
        do {
            return try fetch(
                FetchDescriptor<PlannerEvent>(
                    predicate: PlannerEvent.carryOverEvents(
                        todayStartOfDay: todayStartOfDay
                    )
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+flagging getCarryOverEvents: \(error)"
            )
        }

        return []
    }
}
