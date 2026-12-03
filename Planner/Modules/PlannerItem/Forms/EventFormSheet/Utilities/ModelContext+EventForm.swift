//
//  ModelContext+EventForm.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import SwiftData

extension ModelContext {
    /// The planner datestamps a calendar event is visible in, as a list row or a chip.
    /// Use `listedCalendarEventDatestamps` for anything about positions.
    @MainActor
    func calendarEventDatestamps(
        for ekEvent: EKEvent,
        settings: Settings
    ) -> Set<String> {
        if ekEvent.isAllDay {
            // All day events are floating. Directly compute the datestamps.
            return allDayDatestamps(
                startDate: ekEvent.startDate,
                endDate: ekEvent.endDate,
                timeZoneId: ekEvent.timeZone?.identifier
            )
        }

        return Set(
            getSortedPlannerStartOfDays(
                for: ekEvent.startDate,
                endTime: ekEvent.endDate,
                settings: settings
            ).map(\.datestamp)
        )
    }

    /// The planner datestamps a calendar event is listed in as a row: the planners its start time
    /// falls in (more than one when the planners have different time zones). Only these planners
    /// hold a position for the event. All-day events are only shown as chips, so they have none.
    ///
    /// Note: Planners the event only spans into show it as a chip, so its end time is ignored.
    @MainActor
    func listedCalendarEventDatestamps(
        for ekEvent: EKEvent,
        settings: Settings
    ) -> Set<String> {
        guard !ekEvent.isAllDay else { return [] }

        return Set(
            getSortedPlannerStartOfDays(
                for: ekEvent.startDate,
                settings: settings
            ).map(\.datestamp)
        )
    }
}
