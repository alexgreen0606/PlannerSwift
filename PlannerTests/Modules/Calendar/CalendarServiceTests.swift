//
//  CalendarServiceTests.swift
//  PlannerTests
//

import Combine
import Contacts
import EventKit
import Foundation
import Testing

@testable import Planner

@MainActor
@Suite("Calendar List")
struct CalendarServiceTests {

    // MARK: - Launch

    @Test("Loads calendars as soon as the service is created")
    func loadsOnInit() throws {
        let store = FakeCalendarStore()
        store.addCalendar("Work")
        store.addCalendar("Home")

        let harness = try CalendarTestHarness(store: store)

        #expect(harness.calendarTitles == ["Home", "Work"])
        #expect(harness.calendarService.hasCalendarAccess == true)
    }

    @Test(
        "Loads no calendars without access",
        arguments: [EKAuthorizationStatus.notDetermined, .denied, .restricted]
    )
    func noCalendarsWithoutAccess(status: EKAuthorizationStatus) throws {
        let store = FakeCalendarStore(calendarAuthorization: status)
        store.addCalendar("Work")

        let harness = try CalendarTestHarness(store: store)

        #expect(harness.calendarTitles.isEmpty)
        #expect(harness.calendarService.visibleCalendars(settings: harness.env.settings).isEmpty)
    }

    // MARK: - Outside Changes

    @Test("Picks up a calendar added outside the app")
    func picksUpAddedCalendar() throws {
        let harness = try CalendarTestHarness()
        harness.store.addCalendar("Work")
        #expect(harness.calendarTitles.isEmpty)

        harness.store.addCalendar("Travel")
        harness.store.postChange()

        #expect(harness.calendarTitles == ["Travel", "Work"])
    }

    @Test("Drops a calendar deleted outside the app")
    func dropsDeletedCalendar() throws {
        let store = FakeCalendarStore()
        let work = store.addCalendar("Work")
        store.addCalendar("Home")
        let harness = try CalendarTestHarness(store: store)

        store.removeCalendar(work)
        store.postChange()

        #expect(harness.calendarTitles == ["Home"])
    }

    @Test("Stops listening once the service is gone")
    func stopsListeningWhenReleased() throws {
        let store = FakeCalendarStore()
        let env = try TestEnvironment()
        weak var released: CalendarService?

        do {
            let service = CalendarService(settings: env.settings, calendarStore: store)
            released = service
        }

        #expect(released == nil)

        // Must not crash or resurrect the released service.
        store.postChange()
    }

    // MARK: - Access Changes

    @Test("Loads calendars once access is granted during onboarding")
    func loadsAfterGrant() async throws {
        let store = FakeCalendarStore(
            calendarAuthorization: .notDetermined,
            contactsAuthorization: .notDetermined
        )
        store.addCalendar("Work")
        let harness = try CalendarTestHarness(store: store)
        #expect(harness.calendarService.isOnboardingCalendars)

        let granted = await harness.calendarService.requestCalendarAccess()

        #expect(granted)
        #expect(harness.calendarService.hasCalendarAccess == true)
        #expect(harness.calendarTitles == ["Work"])

        // Still waiting on contacts.
        #expect(harness.calendarService.isOnboardingCalendars)

        await harness.calendarService.requestContactsAccess()

        #expect(harness.calendarService.hasContactsAccess == true)
        #expect(!harness.calendarService.isOnboardingCalendars)
    }

    @Test("Denying calendar access also denies contacts and loads nothing")
    func denyDuringOnboarding() async throws {
        let store = FakeCalendarStore(
            calendarAuthorization: .notDetermined,
            contactsAuthorization: .notDetermined
        )
        store.grantsCalendarAccess = false
        store.addCalendar("Work")
        let harness = try CalendarTestHarness(store: store)

        let granted = await harness.calendarService.requestCalendarAccess()

        #expect(!granted)
        #expect(harness.calendarService.hasCalendarAccess == false)
        #expect(harness.calendarService.hasContactsAccess == false)
        #expect(!harness.calendarService.isOnboardingCalendars)
        #expect(harness.calendarTitles.isEmpty)
    }

    @Test("Loads calendars when access is granted in the Settings app")
    func loadsAfterGrantInSettingsApp() throws {
        let store = FakeCalendarStore(calendarAuthorization: .denied)
        store.addCalendar("Work")
        let harness = try CalendarTestHarness(store: store)

        // The user flips the switch in the Settings app, then returns.
        store.calendarAuthorization = .fullAccess
        harness.calendarService.refreshAccess()

        #expect(harness.calendarService.hasCalendarAccess == true)
        #expect(harness.calendarTitles == ["Work"])
    }

    @Test("Clears calendars when access is revoked")
    func clearsAfterRevoke() throws {
        let store = FakeCalendarStore()
        store.addCalendar("Work")
        let harness = try CalendarTestHarness(store: store)

        store.calendarAuthorization = .denied
        harness.calendarService.refreshAccess()

        #expect(harness.calendarService.hasCalendarAccess == false)
        #expect(harness.calendarTitles.isEmpty)
    }

    @Test("Publishes access changes so views can react")
    func publishesAccessChanges() throws {
        let store = FakeCalendarStore(calendarAuthorization: .denied)
        let harness = try CalendarTestHarness(store: store)

        var publishCount = 0
        let cancellable = harness.calendarService.objectWillChange.sink { publishCount += 1 }
        defer { cancellable.cancel() }

        // No change. Nothing to publish.
        harness.calendarService.refreshAccess()
        #expect(publishCount == 0)

        store.calendarAuthorization = .fullAccess
        harness.calendarService.refreshAccess()
        #expect(publishCount > 0)
    }

    // MARK: - Hidden Calendars

    @Test("Hiding a calendar in Settings removes it from the visible calendars only")
    func hidingCalendar() throws {
        let store = FakeCalendarStore()
        let work = store.addCalendar("Work")
        store.addCalendar("Home")
        let harness = try CalendarTestHarness(store: store)

        harness.toggleVisibility(of: work)

        #expect(harness.calendarTitles == ["Home", "Work"])
        #expect(harness.visibleCalendarTitles == ["Home"])

        harness.toggleVisibility(of: work)

        #expect(harness.visibleCalendarTitles == ["Home", "Work"])
    }
}
