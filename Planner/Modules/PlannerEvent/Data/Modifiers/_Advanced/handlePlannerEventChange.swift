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
        todaystamp: String,
        ekEventStore: EKEventStore,
        showToast: (Toast) -> Void,
        todayService: TodayService,
        plannerCoverStore: PlannerCoverStore,
        settings: Settings
    ) {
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

        // MARK: Update the event's routine variance.
        plannerEvent.updateRoutineVariance(
            in: startOfDay.region.timeZone,
            settings: settings
        )

        // MARK: Place the event in its planner if it moved due to flagging.

        let datestamps = ensureValidPlannerEventPosition(
            for: plannerEvent,
            sourceDatestamp: planner.datestamp,
            todayStartOfDay: todayService.todayStartOfDay,
            settings: settings
        )

        safeSave("handlePlannerEventChange")

        showCarriedOverToastIfMoved(
            datestamps: datestamps,
            sourceDatestamp: planner.datestamp,
            todaystamp: todaystamp,
            showToast: showToast,
            plannerCoverStore: plannerCoverStore
        )
    }
}

/// Displays a toast when a flagged event was carried out of its planner.
@MainActor
func showCarriedOverToastIfMoved(
    /// The datestamps the event is now in.
    datestamps: Set<String>,
    sourceDatestamp: String,
    todaystamp: String,
    showToast: (Toast) -> Void,
    plannerCoverStore: PlannerCoverStore
) {
    guard !datestamps.contains(sourceDatestamp),
        let datestamp = datestamps.first
    else { return }

    showToast(
        Toast(
            title:
                "Event carried to \(datestamp.countdown(todaystamp: todaystamp).lowercased())!",
            subtitle:
                "\(datestamp.dateWithYear) | \(datestamp.weekday)",
            iconConfig: IconConfig(
                name: "arrow.left.arrow.right",
                primaryColor: Color.label
            ),
            action: {
                plannerCoverStore.context = PlannerCoverContext(
                    datestamp: todaystamp
                )
            }
        )
    )
}
