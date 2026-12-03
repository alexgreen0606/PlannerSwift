//
//  ConvertCalendarEventTests.swift
//  PlannerTests
//

import EventKit
import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

@MainActor
@Suite("Converting Calendar Events")
struct ConvertCalendarEventTests {

    // MARK: - Helpers

    /// An unsaved, timed calendar event on the day `days` from today.
    func makeEkEvent(_ env: TestEnvironment, title: String, daysFromToday days: Int, hour: Double) -> EKEvent {
        let ekEvent = EKEvent(eventStore: env.ekEventStore)
        ekEvent.title = title
        ekEvent.startDate = env.time(daysFromToday: days, hour: hour)
        ekEvent.endDate = env.time(daysFromToday: days, hour: hour + 1)
        return ekEvent
    }

    /// Mirrors the data changes `CalendarEventFormView.handleSave` makes when a routine event
    /// occurrence is saved into the calendar.
    func convertToCalendar(
        _ env: TestEnvironment,
        _ occurrence: RoutineEventOccurrence,
        ekEvent: EKEvent
    ) -> EkEventPlannerState {
        let occurrenceState = occurrence.ensureState()
        occurrenceState.ekEventExternalIdentifier = ekEvent.calendarItemExternalIdentifier

        let state = env.context.ensureEkEventPlannerState(for: ekEvent)
        state.sortDates = occurrenceState.sortDates
        state.isCompleted = occurrenceState.isCompleted
        return state
    }

    /// "Remove from Calendar": the Planner form saves the calendar event back as a Planner event.
    @discardableResult
    func convertToPlannerEvent(
        _ env: TestEnvironment,
        _ ekEvent: EKEvent,
        existing state: EkEventPlannerState?,
        draft: DraftPlannerEvent? = nil,
        daysFromToday days: Int = 0
    ) -> Set<String> {
        let draft = draft ?? DraftPlannerEvent(ekEvent: ekEvent, planner: env.planner(daysFromToday: days), settings: env.settings)

        return env.context.convertEkEventToPlannerEvent(
            ekEvent,
            existing: state,
            with: draft,
            destinationDatestamp: env.datestamp(daysFromToday: days),
            todayService: env.todayService,
            settings: env.settings
        )
    }

    func ekEventStateCount(_ env: TestEnvironment) -> Int {
        (try? env.context.fetchCount(FetchDescriptor<EkEventPlannerState>())) ?? -1
    }

    /// Today's planner with an errand at 9 AM followed by the "Gym" and "Read" routine events.
    func setUpToday(_ env: TestEnvironment) throws -> RoutineEventOccurrence {
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        let gym = env.makeSeries(title: "Gym")
        env.makeSeries(title: "Read")
        env.openPlanner(daysFromToday: 0)

        try #require(env.plannerOrder(daysFromToday: 0) == ["Errand", "Gym", "Read"])
        return env.occurrence(of: gym, daysFromToday: 0)
    }

    /// Mirrors "Add to Calendar" from the Planner form: the routine event's draft becomes the
    /// calendar event, then the form saves it (`convertToCalendar`).
    func addToCalendar(
        _ env: TestEnvironment,
        _ occurrence: RoutineEventOccurrence,
        daysFromToday days: Int = 0
    ) -> (EKEvent, EkEventPlannerState) {
        let draft = DraftPlannerEvent(
            routineEventOccurrence: occurrence,
            planner: env.planner(daysFromToday: days),
            settings: env.settings
        )
        let ekEvent = draft.makeEkEvent(
            sourceEkEvent: nil,
            ekEventStore: env.ekEventStore,
            timeZone: env.todayStartOfDay.region.timeZone
        )
        return (ekEvent, convertToCalendar(env, occurrence, ekEvent: ekEvent))
    }

    // MARK: - Tests: Position

    @Test("A routine event converted to a calendar event, moved, then converted back keeps its moved position")
    func routineToCalendarToPlannerKeepsMovedPosition() throws {
        let env = try TestEnvironment()
        let occurrence = try setUpToday(env)
        let routineSortDate = env.sortDate(of: occurrence.ensureState(), daysFromToday: 0)

        let ekEvent = makeEkEvent(env, title: "Gym", daysFromToday: 0, hour: 15)
        let state = convertToCalendar(env, occurrence, ekEvent: ekEvent)

        // Drag the calendar event to the top of the planner. For a calendar event with a state,
        // `setSortDate(_:for:)` writes the new position onto that state.
        // Note: `PlannerItem(ekEvent:)` can't be built here, since the test's event is never saved.
        let movedSortDate = env.time(daysFromToday: 0, hour: 1)
        env.context.ensureEkEventPlannerState(for: ekEvent, existing: state)
            .setSortDate(movedSortDate, in: env.todaystamp)

        convertToPlannerEvent(env, ekEvent, existing: state)

        let restoredState = try #require(env.occurrence(of: occurrence.series, daysFromToday: 0).currentState)
        #expect(env.sortDate(of: restoredState, daysFromToday: 0) == movedSortDate)
        #expect(env.sortDate(of: restoredState, daysFromToday: 0) != routineSortDate)
        #expect(env.plannerOrder(daysFromToday: 0) == ["Gym", "Errand", "Read"])
        #expect(ekEventStateCount(env) == 0)
    }

    @Test("Converting back keeps the moved position even when the list item's state is stale")
    func convertBackWithStaleStateKeepsMovedPosition() throws {
        let env = try TestEnvironment()
        let occurrence = try setUpToday(env)

        let ekEvent = makeEkEvent(env, title: "Gym", daysFromToday: 0, hour: 15)
        let state = convertToCalendar(env, occurrence, ekEvent: ekEvent)
        let movedSortDate = env.time(daysFromToday: 0, hour: 1)
        state.setSortDate(movedSortDate, in: env.todaystamp)

        // The list item was loaded before its state was picked up.
        convertToPlannerEvent(env, ekEvent, existing: nil)

        let restoredState = try #require(env.occurrence(of: occurrence.series, daysFromToday: 0).currentState)
        #expect(env.sortDate(of: restoredState, daysFromToday: 0) == movedSortDate)
        #expect(ekEventStateCount(env) == 0)
    }

    @Test("A calendar event (not from a routine) that was moved keeps its position when converted back")
    func plainCalendarEventKeepsMovedPosition() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"

        let ekEvent = makeEkEvent(env, title: "Lunch", daysFromToday: 0, hour: 12)
        let movedSortDate = env.time(daysFromToday: 0, hour: 1)
        let state = env.context.ensureEkEventPlannerState(for: ekEvent)
        state.setSortDate(movedSortDate, in: env.todaystamp)

        convertToPlannerEvent(env, ekEvent, existing: state)

        #expect(env.listEvents(daysFromToday: 0).map(\.title) == ["Lunch", "Errand"])
        #expect(ekEventStateCount(env) == 0)
    }

    @Test("A calendar event without a saved position is placed at the top of its planner when converted back")
    func convertBackWithoutStateGoesToTop() throws {
        let env = try TestEnvironment()
        env.makeUntimedEvent(daysFromToday: 0, hour: 9).title = "Errand"
        let ekEvent = makeEkEvent(env, title: "Lunch", daysFromToday: 0, hour: 12)

        convertToPlannerEvent(env, ekEvent, existing: nil)

        let plannerEvent = try #require(env.listEvents(daysFromToday: 0).first { $0.title == "Lunch" })
        #expect(env.sortDate(of: plannerEvent, daysFromToday: 0) == nil)

        env.openPlanner(daysFromToday: 0)

        #expect(env.listEvents(daysFromToday: 0).map(\.title) == ["Lunch", "Errand"])
    }

    // MARK: - Tests: Restoring Routine Events

    @Test("Converting a routine event back from the calendar restores the routine event")
    func convertBackRestoresRoutineEvent() throws {
        let env = try TestEnvironment()
        let occurrence = try setUpToday(env)

        let ekEvent = makeEkEvent(env, title: "Gym", daysFromToday: 0, hour: 15)
        let state = convertToCalendar(env, occurrence, ekEvent: ekEvent)

        // The user turns the time off in the Planner form, matching the untimed routine event.
        var draft = DraftPlannerEvent(ekEvent: ekEvent, planner: env.planner(daysFromToday: 0), settings: env.settings)
        draft.hasTime = false
        convertToPlannerEvent(env, ekEvent, existing: state, draft: draft)

        // No separate Planner event. The routine event is back, still following its routine.
        #expect(env.listEvents(daysFromToday: 0).map(\.title) == ["Errand"])
        #expect(env.routineTitles(daysFromToday: 0) == ["Gym", "Read"])

        let restoredState = try #require(occurrence.series.plannerState(on: env.todaystamp))
        #expect(restoredState.ekEventExternalIdentifier == nil)
        #expect(!restoredState.isCustomized)

        // It still follows routine edits.
        var routineDraft = DraftRoutineEventSeries(series: occurrence.series, todaystamp: env.todaystamp)
        routineDraft.title = "Swim"
        env.context.updateRoutineEventSeries(
            occurrence.series,
            with: routineDraft,
            sourceSortedItems: [],
            todayStartOfDay: env.todayStartOfDay,
            ekEventStore: env.ekEventStore
        )
        #expect(env.routineTitles(daysFromToday: 0) == ["Swim", "Read"])
    }

    @Test("A restored routine event keeps the time and title from the calendar form")
    func restoredRoutineEventKeepsFormContent() throws {
        let env = try TestEnvironment()
        let occurrence = try setUpToday(env)

        let ekEvent = makeEkEvent(env, title: "Gym with Sam", daysFromToday: 0, hour: 15)
        let state = convertToCalendar(env, occurrence, ekEvent: ekEvent)

        convertToPlannerEvent(env, ekEvent, existing: state)

        let restored = env.occurrence(of: occurrence.series, daysFromToday: 0)
        #expect(restored.title == "Gym with Sam")
        #expect(restored.time == ekEvent.startDate)
        #expect(restored.state?.isCustomized == true)
        #expect(env.listEvents(daysFromToday: 0).map(\.title) == ["Errand"])

        // Only this day changed. The routine and other days are untouched.
        #expect(occurrence.series.version(on: env.todaystamp)?.title == "Gym")
        #expect(env.routineTitles(daysFromToday: 1) == ["Gym", "Read"])
    }

    @Test("A routine event completed while in the calendar is still completed after converting back")
    func restoredRoutineEventKeepsCompletion() throws {
        let env = try TestEnvironment()
        let occurrence = try setUpToday(env)

        let ekEvent = makeEkEvent(env, title: "Gym", daysFromToday: 0, hour: 15)
        let state = convertToCalendar(env, occurrence, ekEvent: ekEvent)
        state.isCompleted = true

        var draft = DraftPlannerEvent(ekEvent: ekEvent, planner: env.planner(daysFromToday: 0), settings: env.settings)
        draft.hasTime = false
        convertToPlannerEvent(env, ekEvent, existing: state, draft: draft)

        let restored = env.occurrence(of: occurrence.series, daysFromToday: 0)
        #expect(restored.isCompleted)
        #expect(restored.state?.isCustomized == true)
    }

    @Test("Converting a routine event back to a different day moves it to the top of that day")
    func convertBackToAnotherDayGoesToTop() throws {
        let env = try TestEnvironment()
        let occurrence = try setUpToday(env)
        env.makeUntimedEvent(daysFromToday: 1, hour: 9).title = "Tomorrow errand"

        let ekEvent = makeEkEvent(env, title: "Gym", daysFromToday: 0, hour: 15)
        let state = convertToCalendar(env, occurrence, ekEvent: ekEvent)
        state.setSortDate(env.time(daysFromToday: 0, hour: 1), in: env.todaystamp)

        var draft = DraftPlannerEvent(ekEvent: ekEvent, planner: env.planner(daysFromToday: 0), settings: env.settings)
        draft.hasTime = false

        let destinations = env.context.convertEkEventToPlannerEvent(
            ekEvent,
            existing: state,
            with: draft,
            destinationDatestamp: env.datestamp(daysFromToday: 1),
            todayService: env.todayService,
            settings: env.settings
        )

        #expect(destinations == [env.datestamp(daysFromToday: 1)])
        #expect(env.routineTitles(daysFromToday: 0) == ["Read"])

        env.openPlanner(daysFromToday: 1)

        #expect(env.plannerOrder(daysFromToday: 1).prefix(2) == ["Gym", "Tomorrow errand"])
        #expect(env.listEvents(daysFromToday: 1).map(\.title) == ["Tomorrow errand"])
    }
    // MARK: - Tests: Routine Exclusion

    /// Saves the event form for a routine event with the given edits.
    func saveEventForm(
        _ env: TestEnvironment,
        _ occurrence: RoutineEventOccurrence,
        daysFromToday days: Int = 0,
        edit: (inout DraftPlannerEvent) -> Void
    ) {
        let planner = env.planner(daysFromToday: days)
        var draft = DraftPlannerEvent(routineEventOccurrence: occurrence, planner: planner, settings: env.settings)
        edit(&draft)

        _ = env.context.updateRoutineEventOccurrence(
            occurrence,
            with: draft,
            destinationDatestamp: planner.datestamp,
            todayService: env.todayService,
            settings: env.settings
        )
    }

    @Test("An untimed routine event converted back from the calendar keeps its time and stays when the routine is excluded")
    func untimedRoundTripKeepsTime() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")
        let (ekEvent, state) = addToCalendar(env, env.occurrence(of: series, daysFromToday: 0))

        convertToPlannerEvent(env, ekEvent, existing: state)

        let restored = env.occurrence(of: series, daysFromToday: 0)
        #expect(restored.time == ekEvent.startDate)
        #expect(restored.state?.isCustomized == true)
        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true) == ["Gym"])
    }

    @Test("Removing the time from a restored untimed routine event makes it follow the routine again")
    func removingTimeAfterRoundTripRestoresRoutineEvent() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym")
        env.makeSeries(title: "Read")
        let (ekEvent, state) = addToCalendar(env, env.occurrence(of: series, daysFromToday: 0))
        convertToPlannerEvent(env, ekEvent, existing: state)

        // The user opens the restored event and turns its time off.
        saveEventForm(env, env.occurrence(of: series, daysFromToday: 0)) { $0.hasTime = false }

        let restored = env.occurrence(of: series, daysFromToday: 0)
        #expect(restored.time == nil)
        #expect(restored.state?.isCustomized == false)
        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true).isEmpty)
        #expect(env.routineTitles(daysFromToday: 0) == ["Gym", "Read"])
    }

    @Test("A timed routine event round-tripped through the calendar is hidden when the routine is excluded")
    func timedRoundTripRespectsExclusion() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Gym", time: env.routineTime(hour: 7))
        let occurrence = env.occurrence(of: series, daysFromToday: 0)
        let routineTime = occurrence.time

        let (ekEvent, state) = addToCalendar(env, occurrence)
        convertToPlannerEvent(env, ekEvent, existing: state)

        let restored = env.occurrence(of: series, daysFromToday: 0)
        #expect(restored.time == routineTime)
        #expect(restored.state?.isCustomized == false)
        #expect(env.routineTitles(daysFromToday: 0, excludeRoutine: true).isEmpty)
    }
}
