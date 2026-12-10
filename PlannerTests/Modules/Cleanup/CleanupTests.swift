//
//  CleanupTests.swift
//  PlannerTests
//

import EventKit
import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

@MainActor
@Suite("Storage Cleanup")
struct CleanupTests {

    /// How many days back planners can still be shown.
    let CUTOFF_DAYS = -7

    // MARK: - Helpers

    func cleanse(
        _ env: TestEnvironment,
        calendarStore: FakeCalendarStore = FakeCalendarStore()
    ) throws {
        env.context.deleteStaleData(
            minStartOfDay: env.todayStartOfDay + CUTOFF_DAYS.days,
            maxStartOfDay: env.todayStartOfDay + 365.days,
            calendarStore: calendarStore
        )
        try env.context.save()
    }

    func exists<Model: PersistentModel>(_ model: Model, in env: TestEnvironment) throws -> Bool {
        let id = model.persistentModelID
        return try env.context.fetch(FetchDescriptor<Model>())
            .contains { $0.persistentModelID == id }
    }

    func makeEkEventState(
        _ env: TestEnvironment,
        daysFromToday days: Int
    ) -> EkEventPlannerState {
        let ekEvent = EKEvent(eventStore: env.ekEventStore)
        ekEvent.title = "Calendar Event"
        ekEvent.startDate = env.time(daysFromToday: days, hour: 9)
        ekEvent.endDate = env.time(daysFromToday: days, hour: 10)

        // Note: Unsaved events share an identifier, so each state gets its own.
        let state = EkEventPlannerState(ekEvent: ekEvent)
        state.externalIdentifier = UUID().uuidString
        env.context.insert(state)
        return state
    }

    func makeLocation(_ env: TestEnvironment) -> Location {
        let location = Location(
            name: "Madison, WI",
            latitude: 43.07,
            longitude: -89.40,
            timeZoneIdentifier: "America/Chicago"
        )
        env.context.insert(location)
        return location
    }

    // MARK: - Planner Events

    @Test("Planner events before the cutoff are deleted, later ones are kept")
    func plannerEvents() throws {
        let env = try TestEnvironment()
        let expiredUntimed = env.makeUntimedEvent(daysFromToday: CUTOFF_DAYS - 1)
        let expiredTimed = env.makeTimedEvent(daysFromToday: CUTOFF_DAYS - 1, hour: 9)
        let keptUntimed = env.makeUntimedEvent(daysFromToday: CUTOFF_DAYS)
        let keptTimed = env.makeTimedEvent(daysFromToday: CUTOFF_DAYS, hour: 9)

        try cleanse(env)

        #expect(try !exists(expiredUntimed, in: env))
        #expect(try !exists(expiredTimed, in: env))
        #expect(try exists(keptUntimed, in: env))
        #expect(try exists(keptTimed, in: env))
    }

    @Test("Planner events with no day are left for the legacy migration")
    func undatedPlannerEventsKept() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: CUTOFF_DAYS - 1)
        event.datestamp = nil

        try cleanse(env)

        #expect(try exists(event, in: env))
    }

    // MARK: - Calendar Event States

    @Test("Calendar event states only placed before the cutoff are deleted")
    func ekEventStatesPlaced() throws {
        let env = try TestEnvironment()

        let expired = makeEkEventState(env, daysFromToday: CUTOFF_DAYS - 1)
        expired.sortDates = [env.datestamp(daysFromToday: CUTOFF_DAYS - 1): Date()]

        // Ex: a timed event listed in two planners with different time zones.
        let straddling = makeEkEventState(env, daysFromToday: CUTOFF_DAYS - 1)
        straddling.sortDates = [
            env.datestamp(daysFromToday: CUTOFF_DAYS - 1): Date(),
            env.datestamp(daysFromToday: CUTOFF_DAYS): Date(),
        ]

        try cleanse(env)

        #expect(try !exists(expired, in: env))
        #expect(try exists(straddling, in: env))
    }

    @Test("Unplaced calendar event states fall back to their occurrence date")
    func ekEventStatesUnplaced() throws {
        let env = try TestEnvironment()
        let expired = makeEkEventState(env, daysFromToday: CUTOFF_DAYS - 1)
        let upcoming = makeEkEventState(env, daysFromToday: 2)

        let unknownDay = makeEkEventState(env, daysFromToday: CUTOFF_DAYS - 1)
        unknownDay.recurrenceOccurrenceDate = nil

        try cleanse(env)

        #expect(try !exists(expired, in: env))
        #expect(try exists(upcoming, in: env))
        #expect(try exists(unknownDay, in: env))
    }

    @Test("With calendar access, a past-looking state is kept while its event is still in the planners")
    func ekEventStatesLiveEventKept() throws {
        let env = try TestEnvironment()
        let store = FakeCalendarStore(calendarAuthorization: .fullAccess)
        let calendar = store.addCalendar("Work")

        // Ex: placed in a past planner, then the event was moved later in the Calendar app.
        let liveEvent = store.addEvent("Moved", to: calendar, start: env.time(daysFromToday: 3, hour: 9))
        let live = EkEventPlannerState(ekEvent: liveEvent)
        live.externalIdentifier = try #require(liveEvent.calendarItemExternalIdentifier)
        live.sortDates = [env.datestamp(daysFromToday: CUTOFF_DAYS - 1): Date()]
        env.context.insert(live)

        let gone = makeEkEventState(env, daysFromToday: CUTOFF_DAYS - 1)
        gone.sortDates = [env.datestamp(daysFromToday: CUTOFF_DAYS - 1): Date()]

        try cleanse(env, calendarStore: store)

        #expect(try exists(live, in: env))
        #expect(try !exists(gone, in: env))
    }

    @Test("A state whose upcoming event isn't found is kept, in case its calendar is only unavailable")
    func ekEventStatesMissingUpcomingEventKept() throws {
        let env = try TestEnvironment()
        let store = FakeCalendarStore(calendarAuthorization: .fullAccess)
        store.addCalendar("Work")

        let state = makeEkEventState(env, daysFromToday: 3)
        state.sortDates = [env.datestamp(daysFromToday: 3): Date()]

        try cleanse(env, calendarStore: store)

        #expect(try exists(state, in: env))
    }

    @Test("Calendar event states are left alone until calendar access is chosen")
    func ekEventStatesAccessNotDetermined() throws {
        let env = try TestEnvironment()
        let store = FakeCalendarStore(calendarAuthorization: .notDetermined)
        let state = makeEkEventState(env, daysFromToday: CUTOFF_DAYS - 1)

        try cleanse(env, calendarStore: store)

        #expect(try exists(state, in: env))
    }

    @Test("With calendar access denied, past states are deleted by their days alone")
    func ekEventStatesAccessDenied() throws {
        let env = try TestEnvironment()
        let store = FakeCalendarStore(calendarAuthorization: .denied)
        let state = makeEkEventState(env, daysFromToday: CUTOFF_DAYS - 1)

        try cleanse(env, calendarStore: store)

        #expect(try !exists(state, in: env))
    }

    // MARK: - Routine Events

    @Test("Routine planner states before the cutoff are deleted, unless moved after it")
    func routinePlannerStates() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Stretch", startDaysFromToday: -30)

        let expired = env.occurrence(of: series, daysFromToday: CUTOFF_DAYS - 1).ensureState()
        let kept = env.occurrence(of: series, daysFromToday: CUTOFF_DAYS).ensureState()

        let movedForward = env.occurrence(of: series, daysFromToday: CUTOFF_DAYS - 2).ensureState()
        movedForward.isCustomized = true
        movedForward.datestamp = env.todaystamp

        try cleanse(env)

        #expect(try !exists(expired, in: env))
        #expect(try exists(kept, in: env))
        #expect(try exists(movedForward, in: env))
        #expect(try exists(series, in: env))
    }

    @Test("A series that ended before the cutoff is deleted with its versions and placements")
    func endedSeriesDeleted() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Old", startDaysFromToday: -60)
        series.safeVersions.first?.endDatestamp = env.datestamp(daysFromToday: CUTOFF_DAYS - 5)
        let pastState = env.occurrence(of: series, daysFromToday: CUTOFF_DAYS - 10).ensureState()

        try cleanse(env)

        #expect(try !exists(series, in: env))
        #expect(try !exists(pastState, in: env))
        #expect(try env.context.fetchCount(FetchDescriptor<RoutineEventVersion>()) == 0)
        #expect(try env.context.fetchCount(FetchDescriptor<RoutineEventPlacement>()) == 0)
    }

    @Test("An ended series is kept while one of its occurrences is still shown")
    func endedSeriesWithShownStateKept() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Old", startDaysFromToday: -60)
        series.safeVersions.first?.endDatestamp = env.datestamp(daysFromToday: CUTOFF_DAYS - 5)

        let movedForward = env.occurrence(of: series, daysFromToday: CUTOFF_DAYS - 10).ensureState()
        movedForward.isCustomized = true
        movedForward.datestamp = env.todaystamp

        try cleanse(env)

        #expect(try exists(series, in: env))
        #expect(movedForward.series === series)
    }

    @Test("Versions that ended before the cutoff are pruned from an ongoing series")
    func endedVersionsPruned() throws {
        let env = try TestEnvironment()
        let series = env.makeSeries(title: "Edited", startDaysFromToday: -60)
        let oldVersion = try #require(series.safeVersions.first)
        let currentVersion = RoutineEventVersion(
            splitFrom: oldVersion,
            startDatestamp: env.datestamp(daysFromToday: CUTOFF_DAYS - 5)
        )
        oldVersion.endDatestamp = currentVersion.startDatestamp

        try cleanse(env)

        #expect(try exists(series, in: env))
        #expect(try !exists(oldVersion, in: env))
        #expect(try exists(currentVersion, in: env))
    }

    @Test("A series with no versions yet is kept, since CloudKit may still be delivering them")
    func seriesWithoutVersionsKept() throws {
        let env = try TestEnvironment()
        let series = RoutineEventSeries()
        env.context.insert(series)

        try cleanse(env)

        #expect(try exists(series, in: env))
    }

    // MARK: - Planners & Trips

    @Test("Planners before the cutoff are deleted, unless their trip is still ongoing")
    func plannersAndTrips() throws {
        let env = try TestEnvironment()
        let expiredPlanner = env.planner(daysFromToday: CUTOFF_DAYS - 1)
        let keptPlanner = env.planner(daysFromToday: CUTOFF_DAYS)

        let ongoingTrip = Trip()
        ongoingTrip.firstDatestamp = env.datestamp(daysFromToday: CUTOFF_DAYS - 2)
        ongoingTrip.lastDatestamp = env.datestamp(daysFromToday: 2)
        env.context.insert(ongoingTrip)
        let ongoingTripPlanner = env.planner(daysFromToday: CUTOFF_DAYS - 2)
        ongoingTripPlanner.trip = ongoingTrip
        ongoingTrip.planners.safeAppend(ongoingTripPlanner)

        let expiredTrip = Trip()
        expiredTrip.firstDatestamp = env.datestamp(daysFromToday: CUTOFF_DAYS - 4)
        expiredTrip.lastDatestamp = env.datestamp(daysFromToday: CUTOFF_DAYS - 3)
        env.context.insert(expiredTrip)
        let expiredTripPlanner = env.planner(daysFromToday: CUTOFF_DAYS - 3)
        expiredTripPlanner.trip = expiredTrip
        expiredTrip.planners.safeAppend(expiredTripPlanner)

        try cleanse(env)

        #expect(try !exists(expiredPlanner, in: env))
        #expect(try exists(keptPlanner, in: env))
        #expect(try exists(ongoingTrip, in: env))
        #expect(try exists(ongoingTripPlanner, in: env))
        #expect(try !exists(expiredTrip, in: env))
        #expect(try !exists(expiredTripPlanner, in: env))
    }

    // MARK: - Weather

    @Test("Weather for days before the cutoff is deleted")
    func weather() throws {
        let env = try TestEnvironment()

        func makeWeather(daysFromToday days: Int) -> PlannerWeather {
            let startOfDay = (env.todayStartOfDay + days.days).date
            let weather = PlannerWeather(
                coordinateId: "test",
                startOfDay: startOfDay,
                forecast: DailyForecast(
                    date: startOfDay,
                    symbolName: "sun.max",
                    condition: "Clear",
                    highTemp: 70,
                    lowTemp: 50
                )
            )
            env.context.insert(weather)
            return weather
        }

        let expired = makeWeather(daysFromToday: CUTOFF_DAYS - 1)
        let kept = makeWeather(daysFromToday: CUTOFF_DAYS)

        try cleanse(env)

        #expect(try !exists(expired, in: env))
        #expect(try exists(kept, in: env))
    }

    // MARK: - Locations

    @Test("Locations are deleted once nothing uses them, including things deleted by the cleanup")
    func orphanedLocations() throws {
        let env = try TestEnvironment()

        let unused = makeLocation(env)

        let usedByExpiredEvent = makeLocation(env)
        let expiredEvent = env.makeUntimedEvent(daysFromToday: CUTOFF_DAYS - 1)
        expiredEvent.location = usedByExpiredEvent
        usedByExpiredEvent.plannerEvents.safeAppend(expiredEvent)

        let usedByRoutineState = makeLocation(env)
        let series = env.makeSeries(title: "Gym")
        let state = env.occurrence(of: series, daysFromToday: 1).ensureState()
        state.location = usedByRoutineState
        usedByRoutineState.routineEventPlannerStates.safeAppend(state)

        let home = makeLocation(env)
        env.settings.homeLocation = home
        home.settings = env.settings

        try cleanse(env)

        #expect(try !exists(unused, in: env))
        #expect(try !exists(usedByExpiredEvent, in: env))
        #expect(try exists(usedByRoutineState, in: env))
        #expect(try exists(home, in: env))
    }
}
