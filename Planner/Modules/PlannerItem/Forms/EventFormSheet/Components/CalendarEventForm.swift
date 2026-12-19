//
//  CalendarEventForm.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import EventKitUI
import SwiftData
import SwiftUI

/// The calendar half of the event form. Wraps `EditCalendarEventFormView` with a
/// "Remove from Calendar" button that jumps back to the Planner form.
/// When the original item is a Planner event, saving converts it into a calendar event.
struct CalendarEventFormView: View {
    let item: PlannerItem
    /// The calendar event being edited. For Planner events, this is a new, unsaved event.
    let ekEvent: EKEvent
    let planner: Planner
    let settings: Settings
    let removeFromCalendar: () -> Void

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.showToast) private var showToast
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService
    @Environment(\.showPlannerDay) private var showPlannerDay

    // MARK: - Body

    var body: some View {
        // Note: Its own stack, so the bottom bar stays on this sheet. Without one, the toolbar goes
        // to the nearest stack around the presenting view (ex: the planner root, under the sheet).
        // The calendar form draws its own navigation bar, so this stack's bar is hidden.
        NavigationStack {
            EditCalendarEventFormView(
                event: ekEvent,
                ekEventStore: calendarService.ekEventStore,
                onSave: handleCompletion
            )
            .tint(accentColor.swiftUiColor)
            .ignoresSafeArea()
            .toolbarVisibility(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarSpacer(placement: .bottomBar)

                ToolbarItem(placement: .bottomBar) {
                    Button(
                        "Remove from Calendar",
                        action: removeFromCalendar
                    )
                    .fontWeight(.medium)
                }
            }
        }
    }

    // MARK: - Functions

    private func handleCompletion(
        _ action: EKEventEditViewAction,
        _ savedEvent: EKEvent?
    ) {
        switch action {
        case .canceled:
            // Discard any draft values applied by the Planner form.
            ekEvent.rollback()

            // The source event had an empty title. Delete it.
            if item.title.trimmed.isEmpty {
                switch item.source {
                case .plannerEvent(let plannerEvent):
                    modelContext.delete(plannerEvent)

                case .ekEvent(let ekEvent, let state):
                    _ = calendarService.ekEventStore.attemptDeleteEvent(ekEvent)

                    modelContext.deleteEkEventPlannerState(
                        for: ekEvent,
                        existing: state
                    )

                case .routineEvent(let occurrence):
                    modelContext.removeRoutineEventOccurrence(occurrence)
                }

                modelContext.safeSave(
                    "CalendarEventForm handleCompletion canceled"
                )
            }

        case .deleted:
            switch item.source {
            case .plannerEvent(let plannerEvent):
                modelContext.delete(plannerEvent)

            case .ekEvent(let ekEvent, let state):
                modelContext.deleteEkEventPlannerState(
                    for: ekEvent,
                    existing: state
                )

            case .routineEvent(let occurrence):
                modelContext.removeRoutineEventOccurrence(occurrence)
            }

            modelContext.safeSave("CalendarEventForm handleCompletion deleted")

        case .saved:
            if let savedEvent {
                handleSave(savedEvent)
            }

        @unknown default:
            break
        }

        // Note: Calendar changes are picked up by the EKEventStoreChanged notification.
        dismiss()
    }

    private func handleSave(_ savedEvent: EKEvent) {
        // Note: Includes planners the event only spans into as a chip, so no "moved" toast is
        // shown while the event is still visible in the source planner.
        let destinationDatestamps = modelContext.calendarEventDatestamps(
            for: savedEvent,
            settings: settings
        )
        let listedDatestamps = modelContext.listedCalendarEventDatestamps(
            for: savedEvent,
            settings: settings
        )

        switch item.source {
        case .plannerEvent(let plannerEvent):
            // MARK: Planner event moved into the calendar. Carry over its Planner-only data.

            let isCompleted = plannerEvent.isCompleted
            let sortDates = plannerEvent.sortDates

            modelContext.delete(plannerEvent)

            if !savedEvent.isAllDay {
                let state = modelContext.ensureEkEventPlannerState(
                    for: savedEvent
                )

                state.sortDates = sortDates
                state.keepSortDates(in: listedDatestamps)
                state.isCompleted = isCompleted
            }

        case .routineEvent(let occurrence):
            // MARK: Routine event occurrence moved into the calendar. Carry over its Planner-only data.
            // The occurrence stays attached to its routine, hidden behind the calendar event.

            let occurrenceState = occurrence.ensureState()

            occurrenceState.ekEventExternalIdentifier =
                savedEvent.calendarItemExternalIdentifier

            if !savedEvent.isAllDay {
                let state = modelContext.ensureEkEventPlannerState(
                    for: savedEvent
                )

                state.sortDates = occurrenceState.sortDates
                state.keepSortDates(in: listedDatestamps)
                state.isCompleted = occurrenceState.isCompleted
            }

        case .ekEvent(let sourceEkEvent, let state):
            // MARK: Existing calendar event edited.

            guard
                let state = state
                    ?? modelContext.getEkEventPlannerState(for: sourceEkEvent)
            else { break }

            // Keeps the event's Planner data (ex: completion). Planners it moved into place it at
            // their top when they load.
            modelContext.relinkEkEventPlannerState(
                state,
                to: savedEvent,
                settings: settings
            )
        }

        modelContext.safeSave("CalendarEventForm handleSave")

        showEventFormNotification(
            destinationDatestamps: destinationDatestamps,
            sourceDatestamp: planner.datestamp,
            todayService: todayService,
            showToast: showToast,
            showPlannerDay: showPlannerDay
        )
    }
}
