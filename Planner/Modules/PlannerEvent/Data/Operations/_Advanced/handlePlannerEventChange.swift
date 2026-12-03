//
//  handlePlannerEventChange.swift
//  Planner
//
//  Created by Alex Green on 4/2/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

extension ModelContext {
    @MainActor
    func handlePlannerEventChange(
        _ plannerEvent: PlannerEvent,
        in planner: Planner,
        startOfDay: DateInRegion,
        plannerLocation: Location?,
        todayService: TodayService,
        settings: Settings
    ) -> Set<String> {
        if let plannerLocation,
            let (time, updatedText) = plannerEvent.title.extractTime(
                for: startOfDay
            ),
            !updatedText.isEmpty
        {
            // MARK: Title has a time value. Re-configure the event.
            plannerEvent.title = updatedText
            plannerEvent.location = plannerLocation
            plannerEvent.time = time
        }

        // MARK: Clear the event's sort position if it moved due to flagging.

        let datestamps = ensureValidPlannerEventPosition(
            for: plannerEvent,
            todayStartOfDay: todayService.todayStartOfDay,
            settings: settings
        )

        safeSave("handlePlannerEventChange")
        return datestamps
    }
}
