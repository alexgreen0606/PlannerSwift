//
//  DemoBirthdayEventStore.swift
//  Planner
//
//  The simulator doesn't reliably generate the Birthdays calendar's events from Contacts.
//  In demo mode, this store adds synthetic birthday events (backed by real contacts)
//  wherever the Birthdays calendar is searched, so birthdays render exactly like on device.
//  DEBUG only.
//

#if DEBUG

import Contacts
import EventKit
import Foundation
import ObjectiveC

nonisolated final class DemoBirthdayEventStore: EKEventStore, @unchecked Sendable {

    private struct Person {
        let id: String
        let name: String
        let month: Int
        let day: Int
    }

    /// Note: Static, so it's loaded once and safely across threads (events are fetched off the main thread).
    private static let people: [Person] = {
        let keys = [
            CNContactIdentifierKey, CNContactGivenNameKey,
            CNContactFamilyNameKey, CNContactBirthdayKey,
        ] as [CNKeyDescriptor]

        let contacts = (try? CNContactStore().unifiedContacts(
            matching: NSPredicate(value: true),
            keysToFetch: keys
        )) ?? []

        return contacts.compactMap { contact in
            guard let month = contact.birthday?.month,
                let day = contact.birthday?.day
            else { return nil }
            return Person(
                id: contact.identifier,
                name: "\(contact.givenName) \(contact.familyName)",
                month: month,
                day: day
            )
        }
    }()

    private static var calendarsKey: UInt8 = 0

    /// Remembers the requested calendars on the predicate, since its own `calendars` value
    /// doesn't read back as `[EKCalendar]`. Without this, hidden birthday calendars still show.
    override func predicateForEvents(
        withStart startDate: Date,
        end endDate: Date,
        calendars: [EKCalendar]?
    ) -> NSPredicate {
        let predicate = super.predicateForEvents(withStart: startDate, end: endDate, calendars: calendars)
        if let calendars {
            objc_setAssociatedObject(
                predicate, &Self.calendarsKey, calendars, .OBJC_ASSOCIATION_RETAIN
            )
        }
        return predicate
    }

    override func events(matching predicate: NSPredicate) -> [EKEvent] {
        let events = super.events(matching: predicate)

        guard
            let start = predicate.value(forKey: "startDate") as? Date,
            let end = predicate.value(forKey: "endDate") as? Date
        else { return events }

        let calendars = objc_getAssociatedObject(predicate, &Self.calendarsKey) as? [EKCalendar]
        let birthdayCalendar = (calendars ?? self.calendars(for: .event))
            .first { $0.type == .birthday }

        guard let birthdayCalendar else { return events }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current

        var birthdays: [EKEvent] = []
        let startYear = calendar.component(.year, from: start)
        let endYear = calendar.component(.year, from: end)

        // Note: Newer simulators do generate some birthday events. Only fill in the missing ones.
        let realBirthdayContactIds = Set(events.compactMap(\.birthdayContactIdentifier))

        for person in Self.people where !realBirthdayContactIds.contains(person.id) {
            for year in startYear...endYear {
                guard
                    let dayStart = calendar.date(
                        from: DateComponents(year: year, month: person.month, day: person.day)
                    ),
                    let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart),
                    dayEnd > start, dayStart < end
                else { continue }

                // Note: EKEvent's factory init isn't inherited, so swap the class of a real event.
                // The subclass adds no stored properties, so the swap is layout-safe.
                let event = EKEvent(eventStore: self)
                object_setClass(event, DemoBirthdayEvent.self)
                (event as! DemoBirthdayEvent).contactId = person.id
                (event as! DemoBirthdayEvent).demoOccurrence = dayStart
                event.calendar = birthdayCalendar
                (event as! DemoBirthdayEvent).demoTitle = "\(person.name)’s Birthday"
                event.isAllDay = true
                event.startDate = dayStart
                event.endDate = dayStart
                birthdays.append(event)
            }
        }

        return events + birthdays
    }
}

nonisolated final class DemoBirthdayEvent: EKEvent, @unchecked Sendable {
    private static var contactKey: UInt8 = 0
    private static var occurrenceKey: UInt8 = 0
    private static var titleKey: UInt8 = 0

    var demoTitle: String {
        get { objc_getAssociatedObject(self, &Self.titleKey) as? String ?? "" }
        set { objc_setAssociatedObject(self, &Self.titleKey, newValue, .OBJC_ASSOCIATION_RETAIN) }
    }

    override var title: String! {
        get { demoTitle }
        set { demoTitle = newValue ?? "" }
    }

    var contactId: String {
        get { objc_getAssociatedObject(self, &Self.contactKey) as? String ?? "" }
        set { objc_setAssociatedObject(self, &Self.contactKey, newValue, .OBJC_ASSOCIATION_RETAIN) }
    }

    var demoOccurrence: Date {
        get { objc_getAssociatedObject(self, &Self.occurrenceKey) as? Date ?? .distantPast }
        set { objc_setAssociatedObject(self, &Self.occurrenceKey, newValue, .OBJC_ASSOCIATION_RETAIN) }
    }

    override var birthdayContactIdentifier: String? {
        contactId
    }

    override var calendarItemExternalIdentifier: String! {
        "demo-birthday-\(contactId)-\(Int(demoOccurrence.timeIntervalSince1970))"
    }

    override var calendarItemIdentifier: String {
        calendarItemExternalIdentifier
    }

    override var eventIdentifier: String! {
        calendarItemExternalIdentifier
    }

    override var occurrenceDate: Date! {
        demoOccurrence
    }
}

#endif
