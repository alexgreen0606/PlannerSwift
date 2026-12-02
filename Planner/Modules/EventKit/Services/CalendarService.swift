//
//  CalendarService.swift
//  Planner
//
//  Created by Alex Green on 12/16/25.
//

import Combine
import Contacts
import EventKit

/// Owns calendar and contacts access, and keeps the calendar list live.
///
/// Calendars load on init and reload by themselves whenever the event store changes (calendars
/// added, removed, renamed or recolored) or access changes, so callers never need to reload them.
@MainActor
final class CalendarService: ObservableObject {
    let settings: Settings
    let calendarStore: CalendarStore

    @Published private var calendarAccess: EKAuthorizationStatus
    @Published private var contactsAccess: CNAuthorizationStatus
    @Published private var calendarsById: [String: EKCalendar] = [:]

    private var storeChangeObserver: AnyCancellable?

    init(
        settings: Settings,
        calendarStore: CalendarStore = SystemCalendarStore()
    ) {
        self.settings = settings
        self.calendarStore = calendarStore
        self.calendarAccess = calendarStore.calendarAuthorization
        self.contactsAccess = calendarStore.contactsAuthorization

        loadCalendars()

        storeChangeObserver = calendarStore.changes
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.loadCalendars()
                }
            }
    }

    var ekEventStore: EKEventStore {
        calendarStore.ekEventStore
    }

    var cnContactStore: CNContactStore {
        calendarStore.cnContactStore
    }

    // MARK: - Access

    var hasCalendarAccess: Bool? {
        if calendarAccess == .notDetermined {
            return nil
        }

        return [.writeOnly, .fullAccess].contains(calendarAccess)
    }

    var hasContactsAccess: Bool? {
        if hasCalendarAccess == false {
            return false
        }

        if contactsAccess == .notDetermined {
            return nil
        }

        return contactsAccess == .authorized
    }

    var isOnboardingCalendars: Bool {
        hasCalendarAccess == nil || hasContactsAccess == nil
    }

    /// Returns whether access was granted.
    @discardableResult
    func requestCalendarAccess() async -> Bool {
        let granted = await calendarStore.requestCalendarAccess()
        refreshAccess()
        return granted
    }

    func requestContactsAccess() async {
        await calendarStore.requestContactsAccess()
        refreshAccess()
    }

    /// Re-reads access in case it changed in the Settings app while the app was in the background.
    func refreshAccess() {
        let newCalendarAccess = calendarStore.calendarAuthorization
        let newContactsAccess = calendarStore.contactsAuthorization

        if newContactsAccess != contactsAccess {
            contactsAccess = newContactsAccess
        }

        guard newCalendarAccess != calendarAccess else { return }

        calendarAccess = newCalendarAccess
        loadCalendars()
    }

    // MARK: - Calendars

    var sortedCalendars: [EKCalendar] {
        calendarsById.values
            .sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title)
                    == .orderedAscending
            }
    }

    var sortedVisibleCalendars: [EKCalendar] {
        guard hasCalendarAccess == true else { return [] }

        return
            sortedCalendars
            .filter {
                !settings.isCalendarHidden(calendarId: $0.calendarIdentifier)
            }
    }

    private func loadCalendars() {
        guard hasCalendarAccess == true else {
            if !calendarsById.isEmpty {
                calendarsById = [:]
            }
            return
        }

        var calendarMap: [String: EKCalendar] = [:]

        for calendar in calendarStore.eventCalendars() {
            settings.ensureDefaultCalendarIcon(calendar: calendar)
            calendarMap[calendar.calendarIdentifier] = calendar
        }

        calendarsById = calendarMap
    }
}
