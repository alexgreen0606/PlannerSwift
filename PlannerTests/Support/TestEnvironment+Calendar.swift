//
//  TestEnvironment+Calendar.swift
//  PlannerTests
//

import Combine
import Contacts
import EventKit
import Foundation

@testable import Planner

/// Stands in for the system calendar database, which tests can't be granted access to or seed.
///
/// Calendars and events are real `EKCalendar`/`EKEvent` objects that are never saved, so the code
/// under test reads them exactly as it would read the system's.
/// Note: Only touched from the main actor and the search actor's single read, never concurrently.
final class FakeCalendarStore: CalendarStore, @unchecked Sendable {
    let ekEventStore = EKEventStore()
    let cnContactStore = CNContactStore()

    var calendarAuthorization: EKAuthorizationStatus
    var contactsAuthorization: CNAuthorizationStatus

    /// What the next access prompt answers with.
    var grantsCalendarAccess = true
    var grantsContactsAccess = true

    private(set) var calendars: [EKCalendar] = []
    private(set) var events: [EKEvent] = []

    private let changeSubject = PassthroughSubject<Void, Never>()

    init(
        calendarAuthorization: EKAuthorizationStatus = .fullAccess,
        contactsAuthorization: CNAuthorizationStatus = .authorized
    ) {
        self.calendarAuthorization = calendarAuthorization
        self.contactsAuthorization = contactsAuthorization
    }

    // MARK: - Seeding

    /// Adds a calendar without notifying observers (as if it existed before the app launched).
    @discardableResult
    func addCalendar(_ title: String) -> EKCalendar {
        let calendar = EKCalendar(for: .event, eventStore: ekEventStore)
        calendar.title = title
        calendars.append(calendar)
        return calendar
    }

    func removeCalendar(_ calendar: EKCalendar) {
        calendars.removeAll { $0.calendarIdentifier == calendar.calendarIdentifier }
        events.removeAll { $0.calendar.calendarIdentifier == calendar.calendarIdentifier }
    }

    @discardableResult
    func addEvent(
        _ title: String,
        to calendar: EKCalendar,
        start: Date,
        durationHours: Double = 1
    ) -> EKEvent {
        let event = EKEvent(eventStore: ekEventStore)
        event.title = title
        event.calendar = calendar
        event.startDate = start
        event.endDate = start.addingTimeInterval(durationHours * 60 * 60)
        event.timeZone = .current
        events.append(event)
        return event
    }

    /// Simulates EventKit posting `EKEventStoreChanged` (ex: the user edited calendars in the Calendar app).
    func postChange() {
        changeSubject.send()
    }

    // MARK: - CalendarStore

    var changes: AnyPublisher<Void, Never> {
        changeSubject.eraseToAnyPublisher()
    }

    func requestCalendarAccess() async -> Bool {
        calendarAuthorization = grantsCalendarAccess ? .fullAccess : .denied
        return grantsCalendarAccess
    }

    func requestContactsAccess() async {
        contactsAuthorization = grantsContactsAccess ? .authorized : .denied
    }

    func eventCalendars() -> [EKCalendar] {
        // Mirrors EventKit, which hides everything without access.
        guard [.fullAccess, .writeOnly].contains(calendarAuthorization) else { return [] }
        return calendars
    }

    func events(in range: DateInterval, calendars: [EKCalendar]) -> [EKEvent] {
        let calendarIds = Set(calendars.map(\.calendarIdentifier))

        return events.filter {
            calendarIds.contains($0.calendar.calendarIdentifier)
                && $0.startDate < range.end
                && $0.endDate > range.start
        }
    }
}

// MARK: - Calendar Harness

/// A calendar service and planner list wired to a fake calendar store.
@MainActor
struct CalendarTestHarness {
    let env: TestEnvironment
    let store: FakeCalendarStore
    let calendarService: CalendarService
    let plannerListService: PlannerListService

    init(store: FakeCalendarStore = FakeCalendarStore()) throws {
        env = try TestEnvironment()
        self.store = store
        calendarService = CalendarService(settings: env.settings, calendarStore: store)
        plannerListService = PlannerListService(
            modelContext: env.context,
            calendarService: calendarService,
            todayService: env.todayService,
            settings: env.settings
        )
    }

    var calendarTitles: [String] {
        calendarService.sortedCalendars.map(\.title)
    }

    var visibleCalendarTitles: [String] {
        calendarService.sortedVisibleCalendars.map(\.title)
    }

    /// The datestamps the planner list is showing.
    var resultDatestamps: [String] {
        plannerListService.plannerListContext.structuredDatestamps.sorted
    }

    /// Simulates flipping a calendar's switch in Settings → Calendars.
    func toggleVisibility(of calendar: EKCalendar) {
        env.context.toggleCalendarVisibility(in: env.settings, for: calendar)
    }

    /// Submits a search and waits for its results.
    func search(text: String = "", calendars: [EKCalendar] = []) async {
        plannerListService.draftQuery = PlannerSearchQuery(
            text: text,
            calendarIds: Set(calendars.map(\.calendarIdentifier))
        )
        plannerListService.loadPlannerList()
        await plannerListService.searchTask?.value
    }

    /// Waits for the planner list to react to a settings change, then for any search it started.
    /// Note: The planner list observes settings asynchronously, so the reaction lands on a later turn.
    func settle() async {
        for _ in 0..<10 {
            await Task.yield()
        }
        await plannerListService.searchTask?.value
    }
}
