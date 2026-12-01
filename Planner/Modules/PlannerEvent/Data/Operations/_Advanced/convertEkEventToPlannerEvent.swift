//
//  convertEkEventToPlannerEvent.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import EventKit
import SwiftData

extension ModelContext {
    /// Replaces a calendar event with a Planner item ("Remove from Calendar").
    ///
    /// If the calendar event was converted from a routine event occurrence, that occurrence is
    /// restored (with the calendar event's completion). Otherwise, a new Planner event is created.
    /// Either way, the item keeps the calendar event's position in its planner (ex: after it was
    /// dragged).
    ///
    /// Note: The calendar event must already be deleted from the calendar.
    @MainActor
    func convertEkEventToPlannerEvent(
        _ ekEvent: EKEvent,
        /// The state attached to the list item (may be stale or nil).
        existing state: EkEventPlannerState?,
        with draftPlannerEvent: DraftPlannerEvent,
        destinationDatestamp: String,
        sourcePlanner: Planner?,
        todayService: TodayService,
        settings: Settings
    ) -> /// The datestamps the item is now in.
        Set<String>
    {
        let calendarState = state ?? getEkEventPlannerState(for: ekEvent)

        // Read the Planner data before the state is deleted.
        let sortDate = calendarState?.sortDate
        let isCompleted = calendarState?.isCompleted ?? false

        if let calendarState {
            delete(calendarState)
        }

        // MARK: Restore the routine event occurrence the calendar event was converted from.

        if let occurrence = convertedRoutineEventOccurrence(for: ekEvent, settings: settings) {
            let occurrenceState = occurrence.ensureState()

            occurrenceState.ekEventExternalIdentifier = nil

            if let sortDate {
                occurrenceState.sortDate = sortDate
            }

            // Completed occurrences keep their content, even if the routine changes later.
            if isCompleted {
                occurrence.ensureCustomizedState()
            }
            occurrenceState.isCompleted = isCompleted

            // Applies the form's content. The occurrence is only customized when it differs from
            // the routine, and is moved to the top of its new planner if its day changed.
            return updateRoutineEventOccurrence(
                occurrence,
                with: draftPlannerEvent,
                destinationDatestamp: destinationDatestamp,
                sourcePlanner: sourcePlanner,
                todayService: todayService,
                settings: settings
            )
        }

        // MARK: Create a new Planner event.

        return updatePlannerEvent(
            nil,
            with: draftPlannerEvent,
            destinationDatestamp: destinationDatestamp,
            sourcePlanner: sourcePlanner,
            newEventSortDate: sortDate,
            todayService: todayService,
            settings: settings
        )
    }

    // MARK: - Helpers

    /// The routine event occurrence that was converted into the calendar event, if any.
    @MainActor
    private func convertedRoutineEventOccurrence(
        for ekEvent: EKEvent,
        settings: Settings
    ) -> RoutineEventOccurrence? {
        guard let externalIdentifier = ekEvent.calendarItemExternalIdentifier
        else { return nil }

        let states =
            (try? fetch(
                FetchDescriptor<RoutineEventPlannerState>(
                    predicate: RoutineEventPlannerState.convertedStates(
                        externalIdentifier: externalIdentifier
                    )
                )
            )) ?? []

        // Note: A state without a series is never shown, so it can't be restored.
        guard let state = states.first(where: { $0.series != nil }),
            let series = state.series
        else { return nil }

        return RoutineEventOccurrence(
            series: series,
            originDatestamp: state.originDatestamp,
            originStartOfDay: getPlanner(for: state.originDatestamp)
                .startOfDay(settings: settings),
            state: state
        )
    }
}
