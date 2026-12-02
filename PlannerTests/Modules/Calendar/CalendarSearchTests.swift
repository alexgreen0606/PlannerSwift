//
//  CalendarSearchTests.swift
//  PlannerTests
//

import EventKit
import Foundation
import Testing

@testable import Planner

/// Search results must only ever include events from the calendars allowed in Settings.
@MainActor
@Suite("Calendar Search")
struct CalendarSearchTests {

    /// "Dentist" in Work tomorrow and in Home in three days.
    @MainActor
    private struct Fixture {
        let harness: CalendarTestHarness
        let work: EKCalendar
        let home: EKCalendar
        let workDay: String
        let homeDay: String

        init() throws {
            let store = FakeCalendarStore()
            work = store.addCalendar("Work")
            home = store.addCalendar("Home")

            harness = try CalendarTestHarness(store: store)
            let env = harness.env

            store.addEvent("Dentist", to: work, start: env.time(daysFromToday: 1, hour: 10))
            store.addEvent("Dentist", to: home, start: env.time(daysFromToday: 3, hour: 10))

            workDay = env.datestamp(daysFromToday: 1)
            homeDay = env.datestamp(daysFromToday: 3)
        }
    }

    // MARK: - Text Search

    @Test("Finds matching events in every visible calendar")
    func findsInVisibleCalendars() async throws {
        let fixture = try Fixture()

        await fixture.harness.search(text: "Dentist")

        #expect(fixture.harness.resultDatestamps == [fixture.workDay, fixture.homeDay])
    }

    @Test("Hiding a calendar removes its events from the active search")
    func hidingUpdatesActiveSearch() async throws {
        let fixture = try Fixture()
        let harness = fixture.harness
        await harness.search(text: "Dentist")

        harness.toggleVisibility(of: fixture.work)
        await harness.settle()

        #expect(harness.resultDatestamps == [fixture.homeDay])
    }

    @Test("Showing a calendar again adds its events back to the active search")
    func showingUpdatesActiveSearch() async throws {
        let fixture = try Fixture()
        let harness = fixture.harness
        harness.toggleVisibility(of: fixture.work)
        await harness.search(text: "Dentist")
        #expect(harness.resultDatestamps == [fixture.homeDay])

        harness.toggleVisibility(of: fixture.work)
        await harness.settle()

        #expect(harness.resultDatestamps == [fixture.workDay, fixture.homeDay])
    }

    @Test("Hiding every calendar leaves no calendar events in the results")
    func hidingEveryCalendar() async throws {
        let fixture = try Fixture()
        let harness = fixture.harness
        await harness.search(text: "Dentist")

        harness.toggleVisibility(of: fixture.work)
        harness.toggleVisibility(of: fixture.home)
        await harness.settle()

        // Note: EventKit searches every calendar when given none, so this guards against that.
        #expect(harness.resultDatestamps.isEmpty)
    }

    // MARK: - Calendar Filter

    @Test("Hiding a filtered calendar removes it from the filter and its events from the results")
    func hidingFilteredCalendar() async throws {
        let fixture = try Fixture()
        let harness = fixture.harness
        await harness.search(calendars: [fixture.work, fixture.home])
        #expect(harness.resultDatestamps == [fixture.workDay, fixture.homeDay])

        harness.toggleVisibility(of: fixture.work)
        await harness.settle()

        #expect(
            harness.plannerListService.draftQuery.calendarIds
                == [fixture.home.calendarIdentifier]
        )
        #expect(harness.resultDatestamps == [fixture.homeDay])
    }

    @Test("Hiding the only filtered calendar returns to the default planner list")
    func hidingOnlyFilteredCalendar() async throws {
        let fixture = try Fixture()
        let harness = fixture.harness
        await harness.search(calendars: [fixture.work])
        #expect(harness.resultDatestamps == [fixture.workDay])

        harness.toggleVisibility(of: fixture.work)
        await harness.settle()

        #expect(harness.plannerListService.draftQuery.isDefault)
        #expect(harness.plannerListService.activeQuery == nil)
        #expect(harness.resultDatestamps == harness.env.todayService.next30Datestamps)
    }

    // MARK: - No Active Search

    @Test("Hiding a calendar without an active search doesn't start one")
    func hidingWithoutSearch() async throws {
        let fixture = try Fixture()
        let harness = fixture.harness

        harness.toggleVisibility(of: fixture.work)
        await harness.settle()

        #expect(harness.plannerListService.searchTask == nil)
        #expect(harness.plannerListService.activeQuery == nil)
        #expect(harness.resultDatestamps == harness.env.todayService.next30Datestamps)
    }

    // MARK: - Outside Changes

    @Test("A calendar added outside the app is searchable right away")
    func addedCalendarIsSearchable() async throws {
        let fixture = try Fixture()
        let harness = fixture.harness

        let travel = harness.store.addCalendar("Travel")
        harness.store.addEvent(
            "Dentist",
            to: travel,
            start: harness.env.time(daysFromToday: 5, hour: 10)
        )
        harness.store.postChange()

        await harness.search(text: "Dentist")

        #expect(
            harness.resultDatestamps == [
                fixture.workDay,
                fixture.homeDay,
                harness.env.datestamp(daysFromToday: 5),
            ]
        )
    }
}
