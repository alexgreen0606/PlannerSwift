//
//  CalendarStore.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import Combine
import Contacts
import EventKit

/// The EventKit and Contacts reads `CalendarService` and `SearchService` rely on.
/// Note: Lets tests stand in for the system stores, which can't be granted access or seeded in tests.
nonisolated protocol CalendarStore: AnyObject, Sendable {
    /// Used directly by the event forms and other writes that don't go through this protocol.
    var ekEventStore: EKEventStore { get }
    var cnContactStore: CNContactStore { get }

    var calendarAuthorization: EKAuthorizationStatus { get }
    var contactsAuthorization: CNAuthorizationStatus { get }

    /// Fires on the main thread whenever calendars or events change outside the app.
    var changes: AnyPublisher<Void, Never> { get }

    func requestCalendarAccess() async -> Bool
    func requestContactsAccess() async

    func eventCalendars() -> [EKCalendar]

    /// Every event in the calendars that overlaps the range.
    /// Note: An empty `calendars` array returns no events (EventKit would search every calendar).
    func events(in range: DateInterval, calendars: [EKCalendar]) -> [EKEvent]
}

// MARK: - System Store

/// The live store, backed by the system's EventKit and Contacts databases.
/// Note: `EKEventStore` and `CNContactStore` are safe to read from any thread.
nonisolated final class SystemCalendarStore: CalendarStore, @unchecked Sendable {
    #if DEBUG
        let ekEventStore: EKEventStore =
            DemoData.isEnabled ? DemoBirthdayEventStore() : EKEventStore()
    #else
        let ekEventStore = EKEventStore()
    #endif
    let cnContactStore = CNContactStore()

    var calendarAuthorization: EKAuthorizationStatus {
        EKEventStore.authorizationStatus(for: .event)
    }

    var contactsAuthorization: CNAuthorizationStatus {
        CNContactStore.authorizationStatus(for: .contacts)
    }

    var changes: AnyPublisher<Void, Never> {
        // Note: EventKit may post this off the main thread.
        NotificationCenter.default
            .publisher(for: .EKEventStoreChanged, object: ekEventStore)
            .map { _ in () }
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }

    func requestCalendarAccess() async -> Bool {
        (try? await ekEventStore.requestFullAccessToEvents()) ?? false
    }

    func requestContactsAccess() async {
        _ = try? await cnContactStore.requestAccess(for: .contacts)
    }

    func eventCalendars() -> [EKCalendar] {
        ekEventStore.calendars(for: .event)
    }

    func events(in range: DateInterval, calendars: [EKCalendar]) -> [EKEvent] {
        guard !calendars.isEmpty else { return [] }

        return ekEventStore.events(
            matching: ekEventStore.predicateForEvents(
                withStart: range.start,
                end: range.end,
                calendars: calendars
            )
        )
    }
}
