//
//  PlannerEkEventLoader.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import Combine
import Contacts
import EventKit
import Foundation
import SwiftDate

/// Loads a planner's calendar events directly from EventKit (and birthday contacts from Contacts).
@MainActor
final class PlannerEkEventLoader: ObservableObject {
    private let calendarService: CalendarService
    private let loadsInBackground: Bool
    private var startOfDay: DateInRegion
    private var loadTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []

    /// - Parameter loadsInBackground: Fetches off the main thread, so creating the loader never
    ///   blocks (ex: while swiping between planners). Events are empty until `hasLoaded`.
    init(
        calendarService: CalendarService,
        startOfDay: DateInRegion,
        loadsInBackground: Bool = false
    ) {
        self.calendarService = calendarService
        self.startOfDay = startOfDay
        self.loadsInBackground = loadsInBackground

        reload()

        calendarService.ekEventChangesPublisher
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.reload()
            }
            .store(in: &cancellables)
    }

    deinit {
        loadTask?.cancel()
    }

    /// Timed events that start on this day. Displayed as list rows.
    ///  Sorted chronologically.
    @Published private(set) var sortedListEvents: [EKEvent] = []

    /// All-day events on this day, and timed events that span outside of this day.
    /// Sorted by title.
    @Published private(set) var sortedChipEvents: [EKEvent] = []

    /// Birthday calendar events on this day.
    /// Sorted by title.
    @Published private(set) var sortedBirthdayItems: [PlannerBirthdayItem] =
        []

    /// Whether the first load has finished. Always true for a loader that loads on the main thread.
    @Published private(set) var hasLoaded = false

    func update(startOfDay: DateInRegion) {
        self.startOfDay = startOfDay
        reload()
    }

    /// When loading in the background, keeps the current events on screen until the new ones arrive.
    func reload() {
        let range = DateInterval(
            start: startOfDay.date,
            end: (startOfDay + 1.days).date
        )
        let datestamp = startOfDay.datestamp

        guard loadsInBackground else {
            let events = Self.classify(
                calendarService.fetchEkEvents(in: range),
                range: range,
                datestamp: datestamp
            )

            apply(events, thumbnails: nil)
            return
        }

        loadTask?.cancel()

        let calendars = calendarService.sortedVisibleCalendars

        // Note: Passing an empty array to the predicate would search all calendars.
        guard !calendars.isEmpty else {
            apply(ClassifiedEvents(), thumbnails: [:])
            return
        }

        let request = FetchRequest(
            eventStore: calendarService.ekEventStore,
            contactStore: calendarService.cnContactStore,
            calendars: calendars,
            includeThumbnails: calendarService.hasContactsAccess == true,
            range: range,
            datestamp: datestamp
        )

        loadTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                Self.fetch(request)
            }.value

            guard !Task.isCancelled, let self else { return }

            self.apply(result.events, thumbnails: result.birthdayThumbnails)
        }
    }

    private func apply(
        _ events: ClassifiedEvents,
        thumbnails: [String: Data]?
    ) {
        sortedListEvents = events.list
        sortedChipEvents = events.chips
        sortedBirthdayItems = calendarService.makeBirthdayItems(
            events.birthdays,
            thumbnails: thumbnails
        )
        hasLoaded = true
    }

    // MARK: - Background Work

    private struct FetchRequest: @unchecked Sendable {
        let eventStore: EKEventStore
        let contactStore: CNContactStore
        let calendars: [EKCalendar]
        let includeThumbnails: Bool
        let range: DateInterval
        let datestamp: String
    }

    private struct FetchResult: @unchecked Sendable {
        let events: ClassifiedEvents
        let birthdayThumbnails: [String: Data]
    }

    nonisolated private static func fetch(_ request: FetchRequest) -> FetchResult {
        let ekEvents = request.eventStore.events(
            matching: request.eventStore.predicateForEvents(
                withStart: request.range.start,
                end: request.range.end,
                calendars: request.calendars
            )
        )

        let events = classify(
            ekEvents,
            range: request.range,
            datestamp: request.datestamp
        )

        return FetchResult(
            events: events,
            birthdayThumbnails: request.includeThumbnails
                ? CalendarService.fetchBirthdayThumbnails(
                    for: events.birthdays,
                    contactStore: request.contactStore
                )
                : [:]
        )
    }

    // MARK: - Classification

    private struct ClassifiedEvents {
        var list: [EKEvent] = []
        var chips: [EKEvent] = []
        var birthdays: [EKEvent] = []
    }

    /// Sorts a day's events into list rows, chips, and birthdays. Safe to call off the main thread.
    nonisolated private static func classify(
        _ ekEvents: [EKEvent],
        range: DateInterval,
        datestamp: String
    ) -> ClassifiedEvents {
        let dayStart = range.start
        let dayEnd = range.end

        var listEvents: [EKEvent] = []
        var chipEvents: [EKEvent] = []
        var birthdayEvents: [EKEvent] = []

        for ekEvent in ekEvents {
            guard ekEvent.calendarItemExternalIdentifier != nil,
                let startDate = ekEvent.startDate,
                let endDate = ekEvent.endDate
            else { continue }

            if ekEvent.birthdayContactIdentifier != nil {

                // MARK: Birthday events that exist on this day.

                if !ekEvent.isAllDay || allDayRangeContains(
                    datestamp: datestamp,
                    startDate: startDate,
                    endDate: endDate,
                    timeZoneId: ekEvent.timeZone?.identifier
                ) {
                    birthdayEvents.append(ekEvent)
                }

            } else if ekEvent.isAllDay {

                // MARK: All-day events that exist on this day.

                if allDayRangeContains(
                    datestamp: datestamp,
                    startDate: startDate,
                    endDate: endDate,
                    timeZoneId: ekEvent.timeZone?.identifier
                ) {
                    chipEvents.append(ekEvent)
                }

            } else if startDate >= dayStart && startDate < dayEnd {

                // MARK: Timed events that start on this day.

                listEvents.append(ekEvent)

            } else if startDate < dayStart && endDate > dayStart {

                // MARK: Timed events that exist on this day and start before it.

                chipEvents.append(ekEvent)
            }
        }

        return ClassifiedEvents(
            list: listEvents.sorted { $0.startDate < $1.startDate },
            chips: chipEvents.sorted(by: titleOrder),
            birthdays: birthdayEvents.sorted(by: titleOrder)
        )
    }

    // MARK: - Helpers

    /// Changes when a planner's 24-hour window moves and/or when the visible calendars change.
    /// Views observe this to know when to call `update(startOfDay:)`.
    static func reloadKey(
        startOfDay: DateInRegion,
        calendarService: CalendarService
    ) -> String {
        calendarService.ekEventReloadKey(
            range: DateInterval(
                start: startOfDay.date,
                end: (startOfDay + 1.days).date
            )
        )
    }

    nonisolated private static func titleOrder(_ lhs: EKEvent, _ rhs: EKEvent) -> Bool {
        (lhs.title ?? "").localizedStandardCompare(rhs.title ?? "")
            == .orderedAscending
    }
}

// MARK: - Helpers

private func allDayRangeContains(
    datestamp: String,
    startDate: Date,
    endDate: Date,
    timeZoneId: String?
) -> Bool {
    guard
        let timeZone = TimeZone(
            identifier: timeZoneId ?? TimeZone.current.identifier
        )
    else {
        return false
    }

    let region = Region(
        calendar: Calendars.gregorian,
        zone: timeZone,
        locale: Locale.current
    )

    var current =
        startDate
        .in(region: region)
        .dateAtStartOf(.day)

    let end =
        endDate
        .in(region: region)
        .dateAtStartOf(.day)

    while current <= end {
        if current.datestamp == datestamp {
            return true
        }

        current = current + 1.days
    }

    return false
}
