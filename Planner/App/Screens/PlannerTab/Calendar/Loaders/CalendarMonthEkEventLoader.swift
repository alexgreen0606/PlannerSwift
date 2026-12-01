//
//  CalendarMonthEkEventLoader.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import Combine
import Contacts
import EventKit
import os
import SwiftData
import SwiftDate
import SwiftUI

/// Fetches every calendar event overlapping a month grid's range in a single EventKit query.
///
/// The fetch runs off the main thread, so a month never blocks scrolling while it loads. Its
/// events appear when the fetch finishes.
@MainActor
final class CalendarMonthEkEventLoader: ObservableObject {
    private let calendarService: CalendarService
    private let settings: Settings
    private var range: DateInterval?
    private var loadTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []

    @Published private(set) var ekEvents: [EKEvent] = []

    /// Contact thumbnails for birthday events, keyed by contact identifier.
    @Published private(set) var birthdayThumbnails: [String: Data] = [:]

    /// Whether the first fetch has finished. Until then, `ekEvents` is empty only because it
    /// hasn't loaded yet.
    @Published private(set) var hasLoaded = false

    init(
        calendarService: CalendarService,
        settings: Settings,
        range: DateInterval?
    ) {
        self.calendarService = calendarService
        self.settings = settings
        self.range = range

        reload()

        calendarService.ekEventChangesPublisher
            .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
            .sink { [weak self] in
                self?.reload()
            }
            .store(in: &cancellables)
    }

    deinit {
        loadTask?.cancel()
    }

    func update(range: DateInterval?) {
        self.range = range
        reload()
    }

    /// Keeps the current events on screen until the new ones arrive.
    func reload() {
        loadTask?.cancel()

        let calendars = calendarService.visibleCalendars(settings: settings)

        // Note: Passing an empty array to the predicate would search all calendars.
        guard let range, !calendars.isEmpty else {
            ekEvents = []
            birthdayThumbnails = [:]
            hasLoaded = true
            return
        }

        let request = FetchRequest(
            eventStore: calendarService.ekEventStore,
            contactStore: calendarService.cnContactStore,
            calendars: calendars,
            includeThumbnails: calendarService.hasContactsAccess == true,
            range: range
        )

        loadTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Self.fetch(request)
            }.value

            guard !Task.isCancelled, let self else { return }

            self.birthdayThumbnails = result.birthdayThumbnails
            self.ekEvents = result.ekEvents
            self.hasLoaded = true
        }
    }

    // MARK: Background Work

    private struct FetchRequest: @unchecked Sendable {
        let eventStore: EKEventStore
        let contactStore: CNContactStore
        let calendars: [EKCalendar]
        let includeThumbnails: Bool
        let range: DateInterval
    }

    private struct FetchResult: @unchecked Sendable {
        let ekEvents: [EKEvent]
        let birthdayThumbnails: [String: Data]
    }

    nonisolated private static func fetch(_ request: FetchRequest) -> FetchResult {
        let state = CalendarSignposter.shared.beginInterval("CalendarMonthEkFetch")
        defer { CalendarSignposter.shared.endInterval("CalendarMonthEkFetch", state) }

        let ekEvents = request.eventStore.events(
            matching: request.eventStore.predicateForEvents(
                withStart: request.range.start,
                end: request.range.end,
                calendars: request.calendars
            )
        )

        return FetchResult(
            ekEvents: ekEvents,
            birthdayThumbnails: request.includeThumbnails
                ? CalendarService.fetchBirthdayThumbnails(
                    for: ekEvents,
                    contactStore: request.contactStore
                )
                : [:]
        )
    }
}
