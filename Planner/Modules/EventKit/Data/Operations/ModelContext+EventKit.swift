//
//  ModelContext+EventKit.swift
//  Planner
//
//  Created by Alex Green on 11/23/26.
//

import EventKit
import SwiftData
import SwiftDate

extension ModelContext {
    // MARK: - ENSURE

    /// Returns the calendar event's Planner state, creating one if it doesn't exist yet.
    /// Note: A new state has no position. Its planners place it when they load.
    @MainActor
    @discardableResult
    func ensureEkEventPlannerState(
        for ekEvent: EKEvent,
        /// The state attached to the list item (may be stale or nil).
        existing: EkEventPlannerState? = nil
    ) -> EkEventPlannerState {
        if let existing {
            return existing
        }

        if let stored = getEkEventPlannerState(for: ekEvent) {
            return stored
        }

        let newState = EkEventPlannerState(ekEvent: ekEvent)
        insert(newState)
        return newState
    }

    // MARK: - READ

    /// Fetches the persisted Planner state for a calendar event occurrence.
    /// Note: Pending (unsaved) inserts are included, which prevents duplicate states.
    func getEkEventPlannerState(for ekEvent: EKEvent) -> EkEventPlannerState? {
        guard let externalIdentifier = ekEvent.calendarItemExternalIdentifier
        else {
            return nil
        }

        let occurrenceDate: Date? = ekEvent.occurrenceDate

        var descriptor = FetchDescriptor<EkEventPlannerState>(
            predicate: EkEventPlannerState.matching(
                externalIdentifier: externalIdentifier,
                occurrenceDate: occurrenceDate
            )
        )

        descriptor.fetchLimit = 1

        do {
            return try fetch(descriptor).first
        } catch {
            assertionFailure(
                "ERROR ModelContext+eventKit getEkEventPlannerState: \(error)"
            )
        }

        return nil
    }

    /// The states of the calendar events listed in the planner (timed events that start on its day,
    /// matching `PlannerEkEventLoader.sortedListEvents`).
    ///
    /// Note: A state's position can't be queried by planner, so the planner's events are read from
    /// EventKit first. Returns nothing without calendar access.
    func getListEkEventPlannerStates(
        on startOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) -> [EkEventPlannerState] {
        let dayStart = startOfDay.date
        let dayEnd = (startOfDay + 1.days).date

        let listEkEvents = ekEventStore.events(
            matching: ekEventStore.predicateForEvents(
                withStart: dayStart,
                end: dayEnd,
                calendars: nil
            )
        ).filter {
            !$0.isAllDay
                && $0.birthdayContactIdentifier == nil
                && $0.startDate >= dayStart
                && $0.startDate < dayEnd
        }

        guard !listEkEvents.isEmpty else { return [] }

        do {
            return try fetch(
                FetchDescriptor<EkEventPlannerState>(
                    predicate: EkEventPlannerState.matching(
                        ekEvents: listEkEvents
                    )
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+EventKit getListEkEventPlannerStates: \(error)"
            )
        }

        return []
    }

    // MARK: - UPDATE

    /// Keeps a state matched to its calendar event after the event was saved with new dates, and
    /// drops its positions in planners the event left. Planners it moved into place it when they load.
    @MainActor
    func relinkEkEventPlannerState(
        _ state: EkEventPlannerState,
        to savedEkEvent: EKEvent,
        settings: Settings
    ) {
        state.recurrenceOccurrenceDate = savedEkEvent.occurrenceDate

        state.keepSortDates(
            in: listedCalendarEventDatestamps(
                for: savedEkEvent,
                settings: settings
            )
        )
    }

    // MARK: - DELETE

    @MainActor
    func deleteEkEventPlannerState(
        for ekEvent: EKEvent,
        existing: EkEventPlannerState? = nil
    ) {
        if let state = existing ?? getEkEventPlannerState(for: ekEvent) {
            delete(state)
        }
    }
}
