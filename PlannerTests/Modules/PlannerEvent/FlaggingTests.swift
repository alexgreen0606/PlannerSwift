//
//  FlaggingTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

@MainActor
@Suite("Flagging")
struct FlaggingTests {

    // MARK: - Assertions

    /// Checks that exactly one "carried over" toast was shown, and that tapping it slides the planner to today.
    func expectCarriedOverToast(_ env: TestEnvironment, sourceLocation: SourceLocation = #_sourceLocation) {
        let toasts = env.toastRecorder.toasts
        #expect(toasts.count == 1, "Expected one carried-over toast", sourceLocation: sourceLocation)

        guard let toast = toasts.first else { return }

        #expect(toast.titleKey?.hasPrefix("Event carried to") == true, sourceLocation: sourceLocation)
        #expect(toast.iconConfig.name == "arrow.left.arrow.right", sourceLocation: sourceLocation)

        toast.action?()
        #expect(env.toastRecorder.shownPlannerDays == [env.todaystamp], sourceLocation: sourceLocation)
    }

    func expectNoToast(_ env: TestEnvironment, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(env.toastRecorder.toasts.isEmpty, "Expected no toast", sourceLocation: sourceLocation)
    }

    // MARK: - Flag: Future & Today

    @Test("Flagging an untimed event in the future leaves it in its planner")
    func flagFutureUntimedEventStays() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: 5)
        let originalSortDate = env.sortDate(of: event, daysFromToday: 5)

        env.setFlagInline(true, on: env.item(event, daysFromToday: 5), in: env.planner(daysFromToday: 5))

        #expect(event.isFlagged)
        #expect(event.datestamp == env.datestamp(daysFromToday: 5))
        #expect(env.sortDate(of: event, daysFromToday: 5) == originalSortDate)
        expectNoToast(env)
    }

    @Test("Flagging a timed event in the future leaves it and its time unchanged")
    func flagFutureTimedEventStays() throws {
        let env = try TestEnvironment()
        let time = env.time(daysFromToday: 3, hour: 14)
        let event = env.makeTimedEvent(daysFromToday: 3, hour: 14)

        env.setFlagInline(true, on: env.item(event, daysFromToday: 3), in: env.planner(daysFromToday: 3))

        #expect(event.isFlagged)
        #expect(event.time == time)
        #expect(event.datestamp == nil)
        expectNoToast(env)
    }

    @Test("Flagging an event in today's planner leaves it there")
    func flagTodayEventStays() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: 0)
        let originalSortDate = env.sortDate(of: event, daysFromToday: 0)

        env.setFlagInline(true, on: env.item(event, daysFromToday: 0), in: env.planner(daysFromToday: 0))

        #expect(event.datestamp == env.todaystamp)
        #expect(env.sortDate(of: event, daysFromToday: 0) == originalSortDate)
        expectNoToast(env)
    }

    @Test("Flagging a timed event from earlier today leaves it in today with its time")
    func flagEarlierTodayTimedEventStays() throws {
        let env = try TestEnvironment()
        let time = env.time(daysFromToday: 0, hour: 0.5)
        let event = env.makeTimedEvent(daysFromToday: 0, hour: 0.5)

        env.setFlagInline(true, on: env.item(event, daysFromToday: 0), in: env.planner(daysFromToday: 0))

        #expect(event.time == time)
        expectNoToast(env)
    }

    // MARK: - Flag: Past

    @Test("Flagging an untimed event in the past moves it to today and shows a toast")
    func flagPastUntimedEventMovesToToday() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: -3)

        env.setFlagInline(true, on: env.item(event, daysFromToday: -3), in: env.planner(daysFromToday: -3))

        #expect(event.isFlagged)
        #expect(event.datestamp == env.todaystamp)
        #expect(event.time == nil)
        #expect(env.listEvents(daysFromToday: -3).isEmpty)
        #expect(env.listEvents(daysFromToday: 0).contains(event))
        expectCarriedOverToast(env)
    }

    @Test("Flagging a timed event in the past moves it to today as an untimed event and shows a toast")
    func flagPastTimedEventMovesToToday() throws {
        let env = try TestEnvironment()
        let event = env.makeTimedEvent(daysFromToday: -1, hour: 9)

        env.setFlagInline(true, on: env.item(event, daysFromToday: -1), in: env.planner(daysFromToday: -1))

        #expect(event.time == nil)
        #expect(event.datestamp == env.todaystamp)
        #expect(env.listEvents(daysFromToday: -1).isEmpty)
        expectCarriedOverToast(env)
    }

    @Test("An event carried to today is placed at the top of today's planner when it opens")
    func carriedEventIsPlacedAtTopOfToday() throws {
        let env = try TestEnvironment()
        let morning = env.makeUntimedEvent(daysFromToday: 0, hour: 9)
        let afternoon = env.makeUntimedEvent(daysFromToday: 0, hour: 15)
        let pastEvent = env.makeUntimedEvent(daysFromToday: -2)

        env.setFlagInline(true, on: env.item(pastEvent, daysFromToday: -2), in: env.planner(daysFromToday: -2))

        // The event left its old planner, so its position there is dropped.
        #expect(env.sortDate(of: pastEvent, daysFromToday: -2) == nil)
        #expect(env.sortDate(of: pastEvent, daysFromToday: 0) == nil)

        env.openPlanner(daysFromToday: 0)

        #expect(env.listEvents(daysFromToday: 0) == [pastEvent, morning, afternoon])
        #expect(try #require(env.sortDate(of: pastEvent, daysFromToday: 0)) >= env.todayStartOfDay.date)
    }

    @Test("Flagging a completed event in the past leaves it in its planner")
    func flagPastCompletedEventStays() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: -3, isCompleted: true)

        env.setFlagInline(true, on: env.item(event, daysFromToday: -3), in: env.planner(daysFromToday: -3))

        #expect(event.isFlagged)
        #expect(event.datestamp == env.datestamp(daysFromToday: -3))
        expectNoToast(env)
    }

    // MARK: - Unflag

    @Test("Unflagging an event in a past, today, or future planner leaves it there", arguments: [-4, 0, 4])
    func unflagEventStays(daysFromToday: Int) throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: daysFromToday, isFlagged: true)
        let originalSortDate = env.sortDate(of: event, daysFromToday: daysFromToday)

        env.setFlagInline(
            false,
            on: env.item(event, daysFromToday: daysFromToday),
            in: env.planner(daysFromToday: daysFromToday)
        )

        #expect(!event.isFlagged)
        #expect(event.datestamp == env.datestamp(daysFromToday: daysFromToday))
        #expect(env.sortDate(of: event, daysFromToday: daysFromToday) == originalSortDate)
        expectNoToast(env)
    }

    @Test("Unflagging an event that was carried into today leaves it in today")
    func unflagCarriedEventStaysInToday() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: -2)
        env.setFlagInline(true, on: env.item(event, daysFromToday: -2), in: env.planner(daysFromToday: -2))
        env.openPlanner(daysFromToday: 0)
        let carriedSortDate = env.sortDate(of: event, daysFromToday: 0)

        let toastsAfterFlag = env.toastRecorder.toasts.count
        env.setFlagInline(false, on: env.item(event, daysFromToday: 0), in: env.planner(daysFromToday: 0))

        #expect(!event.isFlagged)
        #expect(event.datestamp == env.todaystamp)
        #expect(env.sortDate(of: event, daysFromToday: 0) == carriedSortDate)
        #expect(env.toastRecorder.toasts.count == toastsAfterFlag)
    }

    @Test("Unflagging a timed event keeps its time")
    func unflagTimedEventKeepsTime() throws {
        let env = try TestEnvironment()
        let time = env.time(daysFromToday: 2, hour: 18)
        let event = env.makeTimedEvent(daysFromToday: 2, hour: 18, isFlagged: true)

        env.setFlagInline(false, on: env.item(event, daysFromToday: 2), in: env.planner(daysFromToday: 2))

        #expect(event.time == time)
        expectNoToast(env)
    }

    // MARK: - Event Form

    @Test("Flagging a past event from the event form moves it to today and shows a move toast")
    func formFlagPastEventMovesToToday() throws {
        let env = try TestEnvironment()
        let planner = env.planner(daysFromToday: -3)
        let event = env.makeUntimedEvent(daysFromToday: -3)

        var draft = DraftPlannerEvent(
            plannerEvent: event,
            planner: planner,
            ekEventStore: env.ekEventStore,
            settings: env.settings
        )
        draft.isFlagged = true

        let destinations = env.context.updatePlannerEvent(
            event,
            with: draft,
            destinationDatestamp: planner.datestamp,
            todayService: env.todayService,
            settings: env.settings
        )

        showEventFormNotification(
            destinationDatestamps: destinations,
            sourceDatestamp: planner.datestamp,
            todayService: env.todayService,
            showToast: env.toastRecorder.showToast,
            showPlannerDay: env.toastRecorder.showPlannerDay
        )

        #expect(destinations == [env.todaystamp])
        #expect(event.datestamp == env.todaystamp)

        let toast = try #require(env.toastRecorder.toasts.first)
        #expect(env.toastRecorder.toasts.count == 1)
        #expect(toast.titleKey == "Successfully moved event!")
        toast.action?()
        #expect(env.toastRecorder.shownPlannerDays == [env.todaystamp])
    }

    @Test("Unflagging from the event form leaves the event in its planner")
    func formUnflagEventStays() throws {
        let env = try TestEnvironment()
        let planner = env.planner(daysFromToday: 0)
        let event = env.makeUntimedEvent(daysFromToday: 0, isFlagged: true)

        var draft = DraftPlannerEvent(
            plannerEvent: event,
            planner: planner,
            ekEventStore: env.ekEventStore,
            settings: env.settings
        )
        draft.isFlagged = false

        let destinations = env.context.updatePlannerEvent(
            event,
            with: draft,
            destinationDatestamp: planner.datestamp,
            todayService: env.todayService,
            settings: env.settings
        )

        showEventFormNotification(
            destinationDatestamps: destinations,
            sourceDatestamp: planner.datestamp,
            todayService: env.todayService,
            showToast: env.toastRecorder.showToast,
            showPlannerDay: env.toastRecorder.showPlannerDay
        )

        #expect(!event.isFlagged)
        #expect(destinations == [env.todaystamp])
        expectNoToast(env)
    }

    // MARK: - Carry Over (App Launch / New Day)

    @Test("Carry-over moves only flagged, incomplete, past events to the top of today in their original order")
    func carryOverMovesOnlyEligibleEvents() throws {
        let env = try TestEnvironment()

        let todayEvent = env.makeUntimedEvent(daysFromToday: 0, hour: 9)
        let olderFlagged = env.makeUntimedEvent(daysFromToday: -5, isFlagged: true)
        let newerFlagged = env.makeTimedEvent(daysFromToday: -1, hour: 8, isFlagged: true)
        let unflagged = env.makeUntimedEvent(daysFromToday: -2)
        let completed = env.makeUntimedEvent(daysFromToday: -2, isFlagged: true, isCompleted: true)
        let futureFlagged = env.makeUntimedEvent(daysFromToday: 2, isFlagged: true)

        env.context.carryOverFlaggedEvents(todayService: env.todayService, ekEventStore: env.ekEventStore)

        #expect(env.listEvents(daysFromToday: 0) == [olderFlagged, newerFlagged, todayEvent])
        #expect(newerFlagged.time == nil)

        #expect(unflagged.datestamp == env.datestamp(daysFromToday: -2))
        #expect(completed.datestamp == env.datestamp(daysFromToday: -2))
        #expect(futureFlagged.datestamp == env.datestamp(daysFromToday: 2))
    }

    @Test("Carry-over does nothing when there are no flagged past events")
    func carryOverWithNothingToCarry() throws {
        let env = try TestEnvironment()
        let todayEvent = env.makeUntimedEvent(daysFromToday: 0)
        let originalSortDate = env.sortDate(of: todayEvent, daysFromToday: 0)

        env.context.carryOverFlaggedEvents(todayService: env.todayService, ekEventStore: env.ekEventStore)

        #expect(env.listEvents(daysFromToday: 0) == [todayEvent])
        #expect(env.sortDate(of: todayEvent, daysFromToday: 0) == originalSortDate)
    }

    // MARK: - Routine Event Occurrences

    @Test("Flagging a routine event in the past moves it to today and shows a toast")
    func flagPastRoutineOccurrenceMovesToToday() throws {
        let env = try TestEnvironment()
        let occurrence = env.makeRoutineOccurrence(daysFromToday: -2)

        env.setFlagInline(
            true,
            on: env.item(occurrence, daysFromToday: -2),
            in: env.planner(daysFromToday: -2)
        )

        let state = try #require(occurrence.series.plannerState(on: occurrence.originDatestamp))
        #expect(state.isFlagged)
        #expect(state.isCustomized)
        #expect(state.datestamp == env.todaystamp)
        #expect(state.belongs(toPlannerOn: env.todayStartOfDay))
        expectCarriedOverToast(env)
    }

    @Test("Flagging a routine event in the future leaves it in its planner")
    func flagFutureRoutineOccurrenceStays() throws {
        let env = try TestEnvironment()
        let occurrence = env.makeRoutineOccurrence(daysFromToday: 2)

        env.setFlagInline(
            true,
            on: env.item(occurrence, daysFromToday: 2),
            in: env.planner(daysFromToday: 2)
        )

        let state = try #require(occurrence.series.plannerState(on: occurrence.originDatestamp))
        #expect(state.isFlagged)
        #expect(state.belongs(toPlannerOn: env.todayStartOfDay + 2.days))
        expectNoToast(env)
    }

    @Test("Unflagging a routine event leaves it in its planner")
    func unflagRoutineOccurrenceStays() throws {
        let env = try TestEnvironment()
        let unplaced = env.makeRoutineOccurrence(daysFromToday: 1)
        let flaggedState = unplaced.ensureState()
        flaggedState.isFlagged = true

        // Reload the occurrence with its state attached, as the planner's loader would.
        let occurrence = RoutineEventOccurrence(
            series: unplaced.series,
            originDatestamp: unplaced.originDatestamp,
            originStartOfDay: unplaced.originStartOfDay,
            state: flaggedState
        )

        env.setFlagInline(
            false,
            on: env.item(occurrence, daysFromToday: 1),
            in: env.planner(daysFromToday: 1)
        )

        let state = try #require(occurrence.series.plannerState(on: occurrence.originDatestamp))
        #expect(!state.isFlagged)
        #expect(state.belongs(toPlannerOn: env.todayStartOfDay + 1.days))
        expectNoToast(env)
    }

    @Test("Unflagging a routine event whose loaded state is stale still unflags it")
    func unflagRoutineOccurrenceWithStaleStateStays() throws {
        let env = try TestEnvironment()

        // The occurrence was loaded before its flagged state reached the planner's query
        // (see the stale-state note in `placePlannerItems`), so `occurrence.state` is nil
        // while a flagged state is stored on the series.
        let occurrence = env.makeRoutineOccurrence(daysFromToday: 1)
        occurrence.ensureState().isFlagged = true

        env.setFlagInline(
            false,
            on: env.item(occurrence, daysFromToday: 1),
            in: env.planner(daysFromToday: 1)
        )

        let state = try #require(occurrence.series.plannerState(on: occurrence.originDatestamp))
        #expect(!state.isFlagged)
        #expect(state.belongs(toPlannerOn: env.todayStartOfDay + 1.days))
        expectNoToast(env)
    }

    // MARK: - Toast Helper

    @Test("No carried-over toast is shown when the event is still in its source planner")
    func noToastWhenStillInSource() throws {
        let env = try TestEnvironment()

        showCarriedOverToastIfMoved(
            datestamps: [env.todaystamp, env.datestamp(daysFromToday: 1)],
            sourceDatestamp: env.todaystamp,
            todaystamp: env.todaystamp,
            showToast: env.toastRecorder.showToast,
            showPlannerDay: env.toastRecorder.showPlannerDay
        )

        expectNoToast(env)
    }

    @Test("No carried-over toast is shown when the event belongs to no planner")
    func noToastWhenInNoPlanner() throws {
        let env = try TestEnvironment()

        showCarriedOverToastIfMoved(
            datestamps: [],
            sourceDatestamp: env.todaystamp,
            todaystamp: env.todaystamp,
            showToast: env.toastRecorder.showToast,
            showPlannerDay: env.toastRecorder.showPlannerDay
        )

        expectNoToast(env)
    }
}
