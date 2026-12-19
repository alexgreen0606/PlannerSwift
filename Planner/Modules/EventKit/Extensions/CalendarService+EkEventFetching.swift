//
//  CalendarService+EkEventFetching.swift
//  Planner
//
//  Created by Alex Green on 11/27/26.
//

import Combine
import Contacts
import EventKit
import Foundation

/// Shared EventKit reads used by the planner and calendar loaders.
extension CalendarService {

    // MARK: - Events

    /// Every event in the visible calendars that overlaps the range.
    func fetchEkEvents(in range: DateInterval) -> [EKEvent] {
        guard !sortedVisibleCalendars.isEmpty else { return [] }
        
        return calendarStore.events(
            in: range,
            calendars: sortedVisibleCalendars
        )
    }

    /// Changes when the range moves and/or when the visible calendars change.
    /// Views observe this to know when to reload, since neither change posts `EKEventStoreChanged`.
    func ekEventReloadKey(range: DateInterval?) -> String {
        let calendarIds = sortedVisibleCalendars
            .map(\.calendarIdentifier)
            .sorted()
            .joined(separator: ",")

        let start = range?.start.timeIntervalSince1970 ?? 0
        let end = range?.end.timeIntervalSince1970 ?? 0

        return "\(start)|\(end)|\(calendarIds)"
    }

    /// Fires whenever calendar events or contacts change outside of the app's view of them.
    var ekEventChangesPublisher: AnyPublisher<Void, Never> {
        NotificationCenter.default
            .publisher(for: .EKEventStoreChanged, object: ekEventStore)
            .merge(
                with: NotificationCenter.default.publisher(
                    for: .CNContactStoreDidChange
                )
            )
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    // MARK: - Birthdays

    /// Contact thumbnails for the birthday events, keyed by contact identifier.
    /// Note: Only lightweight keys are fetched. The full contact is loaded when its sheet opens.
    func birthdayThumbnails(for ekEvents: [EKEvent]) -> [String: Data] {
        guard hasContactsAccess == true else { return [:] }

        return Self.fetchBirthdayThumbnails(
            for: ekEvents,
            contactStore: cnContactStore
        )
    }

    /// Fetches the thumbnails without checking access. Safe to call off the main thread.
    nonisolated static func fetchBirthdayThumbnails(
        for ekEvents: [EKEvent],
        contactStore: CNContactStore
    ) -> [String: Data] {
        let contactIds = Array(
            Set(ekEvents.compactMap(\.birthdayContactIdentifier))
        )

        guard !contactIds.isEmpty else { return [:] }

        do {
            let contacts = try contactStore.unifiedContacts(
                matching: CNContact.predicateForContacts(
                    withIdentifiers: contactIds
                ),
                keysToFetch: [
                    CNContactIdentifierKey,
                    CNContactThumbnailImageDataKey,
                ] as [CNKeyDescriptor]
            )

            var thumbnails: [String: Data] = [:]

            for contact in contacts {
                thumbnails[contact.identifier] = contact.thumbnailImageData
            }

            return thumbnails
        } catch {
            assertionFailure(
                "ERROR CalendarService birthdayThumbnails: \(error)"
            )
            return [:]
        }
    }

    /// Pairs birthday events with their contact thumbnails.
    /// - Parameter thumbnails: Already-fetched thumbnails (ex: from a background fetch). Fetched
    ///   here when nil.
    func makeBirthdayItems(
        _ ekEvents: [EKEvent],
        thumbnails: [String: Data]? = nil
    ) -> [PlannerBirthdayItem] {
        let thumbnails = thumbnails ?? birthdayThumbnails(for: ekEvents)

        return ekEvents.compactMap { ekEvent in
            guard let contactId = ekEvent.birthdayContactIdentifier else {
                return nil
            }

            return PlannerBirthdayItem(
                ekEvent: ekEvent,
                contactIdentifier: contactId,
                thumbnailData: thumbnails[contactId]
            )
        }
    }
}
