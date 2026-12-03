//
//  updatePlannerEvent.swift
//  Planner
//
//  Created by Alex Green on 5/31/26.
//

import EventKit
import SwiftData

extension ModelContext {
    @MainActor
    func updatePlannerEvent(
        _ sourcePlannerEvent: PlannerEvent?,
        with draftPlannerEvent: DraftPlannerEvent,
        destinationDatestamp: String,
        /// The positions of a newly created event. Empty places it at the top of its planners.
        newEventSortDates: [String: Date] = [:],
        todayService: TodayService,
        settings: Settings,
    ) -> /// The datestamps the event is now in.
        Set<String>
    {
        let event =
            sourcePlannerEvent
            ?? PlannerEvent(
                datestamp: destinationDatestamp,
                sortDates: newEventSortDates
            )

        // MARK: Save draft to planner event.

        event.title = draftPlannerEvent.title.trimmed
        event.notes = draftPlannerEvent.notes.trimmed
        event.location = draftPlannerEvent.location
        event.isFlagged = draftPlannerEvent.isFlagged

        if draftPlannerEvent.hasTime {
            event.time = draftPlannerEvent.date
            event.datestamp = nil
        } else {
            event.datestamp = destinationDatestamp
            event.time = nil
        }

        // MARK: Clear the event's sort dates if it has moved days.

        let destinationDatestamps = ensureValidPlannerEventPosition(
            for: event,
            todayStartOfDay: todayService.todayStartOfDay,
            settings: settings
        )

        // Note: Saving the context here will delete the location.
        // Allow the context to auto-save when ready.
        
        insertIfNeeded(event)
        return destinationDatestamps
    }
}
