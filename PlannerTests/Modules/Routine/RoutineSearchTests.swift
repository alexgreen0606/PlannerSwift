//
//  RoutineSearchTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

/// Search and the calendar only ever show modified (customized) routine events.
@MainActor
@Suite("Routine Search")
struct RoutineSearchTests {

    // MARK: - Helpers

    /// The routine events the calendar shows in a week starting today, as "title@daysFromToday".
    func calendarRoutineEvents(
        _ env: TestEnvironment,
        query: PlannerSearchQuery? = nil
    ) throws -> Set<String> {
        let days: [CalendarDay?] = (0..<7).map { days in
            let startOfDay = env.todayStartOfDay + days.days

            return CalendarDay(
                gridIndex: days,
                datestamp: startOfDay.datestamp,
                start: startOfDay.date,
                end: (startOfDay + 1.days).date,
                region: startOfDay.region,
                planner: nil
            )
        }

        let states = try env.context.fetch(
            FetchDescriptor<RoutineEventPlannerState>(
                predicate: RoutineEventPlannerState.customizedStates(
                    start: env.todayStartOfDay.date,
                    end: (env.todayStartOfDay + 7.days).date,
                    minDatestamp: env.datestamp(daysFromToday: 0),
                    maxDatestamp: env.datestamp(daysFromToday: 6)
                )
            )
        )

        let layout = CalendarMonthLayoutBuilder.build(
            days: days,
            ekEventItems: [],
            birthdayThumbnails: [:],
            plannerEvents: [],
            customizedRoutineEventStates: states,
            laneCount: 20,
            activeQuery: query
        )

        var result: Set<String> = []

        for segment in layout.weeks.flatMap(\.segments) {
            guard case .routineEvent = segment.item.kind else { continue }
            result.insert("\(segment.item.title)@\(segment.startColumn)")
        }

        return result
    }

    // MARK: - Search

    @Test("Search ignores generic routine events")
    func searchIgnoresGenericOccurrences() async throws {
        let harness = try CalendarTestHarness()
        harness.env.makeSeries(title: "Gym")

        await harness.search(text: "Gym")

        #expect(harness.resultDatestamps.isEmpty)
    }

    @Test("Search matches an edited routine event by its edited content, in the planner it moved to")
    func searchFindsEditedOccurrences() async throws {
        let harness = try CalendarTestHarness()
        let env = harness.env
        let series = env.makeSeries(title: "Gym")

        let state = env.occurrence(of: series, daysFromToday: 1).ensureCustomizedState()
        state.title = "Dentist"
        state.datestamp = env.datestamp(daysFromToday: 3)

        await harness.search(text: "Dentist")

        #expect(harness.resultDatestamps == [env.datestamp(daysFromToday: 3)])
    }

    @Test("Search finds edited timed routine events")
    func searchFindsEditedTimedOccurrences() async throws {
        let harness = try CalendarTestHarness()
        let env = harness.env
        let series = env.makeSeries(title: "Run", time: env.routineTime(hour: 7))

        env.occurrence(of: series, daysFromToday: 2).ensureCustomizedState().title = "Long run"

        await harness.search(text: "Long run")

        #expect(harness.resultDatestamps == [env.datestamp(daysFromToday: 2)])
    }

    @Test("Search skips routine events that were only completed, or deleted after editing")
    func searchSkipsCompletedAndRemoved() async throws {
        let harness = try CalendarTestHarness()
        let env = harness.env
        let series = env.makeSeries(title: "Gym")

        env.occurrence(of: series, daysFromToday: 1).ensureCustomizedState().isCompleted = true

        let removed = env.occurrence(of: series, daysFromToday: 2)
        removed.ensureCustomizedState().title = "Gym (legs)"
        env.context.removeRoutineEventOccurrence(removed)

        await harness.search(text: "Gym")

        #expect(harness.resultDatestamps.isEmpty)
    }

    @Test("Filtering by calendar never matches routine events")
    func calendarFilterExcludesRoutineEvents() async throws {
        let store = FakeCalendarStore()
        let work = store.addCalendar("Work")
        let harness = try CalendarTestHarness(store: store)
        let env = harness.env
        let series = env.makeSeries(title: "Gym")
        env.occurrence(of: series, daysFromToday: 1).ensureCustomizedState().title = "Gym (legs)"

        await harness.search(calendars: [work])

        #expect(harness.resultDatestamps.isEmpty)
    }

    // MARK: - Calendar

    @Test("The calendar shows only edited routine events, filtered by the active search")
    func calendarShowsOnlyEdited() throws {
        let env = try TestEnvironment()
        let gym = env.makeSeries(title: "Gym")
        let read = env.makeSeries(title: "Read")

        env.occurrence(of: gym, daysFromToday: 2).ensureCustomizedState().title = "Gym (legs)"
        env.occurrence(of: read, daysFromToday: 3).ensureCustomizedState().title = "Read novel"
        env.occurrence(of: read, daysFromToday: 4).ensureCustomizedState().isCompleted = true

        #expect(try calendarRoutineEvents(env) == ["Gym (legs)@2", "Read novel@3"])
        #expect(
            try calendarRoutineEvents(env, query: PlannerSearchQuery(text: "Gym", calendarIds: []))
                == ["Gym (legs)@2"]
        )
    }
}
