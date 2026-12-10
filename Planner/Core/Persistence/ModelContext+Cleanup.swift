//
//  ModelContext+Cleanup.swift
//  Planner
//
//  Created by Alex Green on 3/20/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

extension ModelContext {
    /// Deletes data that only belongs to planners before the cutoff day, which can no longer be shown.
    ///
    /// Note: Legacy data is left alone. The legacy migrations convert or delete it.
    @MainActor
    func deleteStaleData(
        minStartOfDay: DateInRegion,
        maxStartOfDay: DateInRegion,
        calendarStore: CalendarStore
    ) {
        let minDatestamp = minStartOfDay.datestamp
        let minDate = minStartOfDay.date

        do {
            // Order matters: routine series are only deleted once their stale planner states are,
            // and locations only once everything that used them is.
            try deleteExpiredPlannerEvents(
                minDate: minDate,
                minDatestamp: minDatestamp
            )
            try deleteExpiredEkEventPlannerStates(
                minStartOfDay: minStartOfDay,
                maxStartOfDay: maxStartOfDay,
                calendarStore: calendarStore
            )
            try deleteExpiredRoutineEventPlannerStates(
                minStartOfDay: minStartOfDay
            )
            try deleteEndedRoutineEventSeries(minDatestamp: minDatestamp)
            try deleteExpiredTripsAndPlanners(minDatestamp: minDatestamp)
            try deleteExpiredWeather(minDate: minDate)
            try deleteOrphanedLocations()
        } catch {
            assertionFailure("ModelContext+Cleanup deleteStaleData: \(error)")
        }

        // Note: DO NOT save the context here.
        // This will be done in the parent that invoked this function.
    }

    // MARK: - Steps

    private func deleteExpiredPlannerEvents(
        minDate: Date,
        minDatestamp: String
    ) throws {
        // Note: Every current event has a time or a datestamp. Events with neither are legacy
        // calendar events still waiting on their migration, so they are kept.
        let expiredEvents = try fetch(
            FetchDescriptor<PlannerEvent>(
                predicate: #Predicate<PlannerEvent> { event in
                    if let time = event.time {
                        return time < minDate
                    } else if let datestamp = event.datestamp {
                        return datestamp < minDatestamp
                    } else {
                        return false
                    }
                }
            )
        )

        for event in expiredEvents {
            delete(event)
        }
    }

    /// Deletes the states of calendar events that can no longer be shown.
    ///
    /// With full calendar access, a state is kept while its event still overlaps the planner bounds
    /// (ex: a recurring occurrence moved later in the Calendar app). Otherwise, its days come from the
    /// planners it was placed in, or its occurrence date (the event's start, for non-recurring events)
    /// when unplaced.
    ///
    /// Note: A state whose event isn't found is never deleted for that alone. A calendar account that is
    /// switched off or still syncing would otherwise wipe every one of its states.
    /// Note: Skipped while calendar access hasn't been chosen, since the events may soon be readable.
    private func deleteExpiredEkEventPlannerStates(
        minStartOfDay: DateInRegion,
        maxStartOfDay: DateInRegion,
        calendarStore: CalendarStore
    ) throws {
        let authorization = calendarStore.calendarAuthorization
        guard authorization != .notDetermined else { return }

        let minDatestamp = minStartOfDay.datestamp
        let minDate = minStartOfDay.date

        let pastStates = try fetch(FetchDescriptor<EkEventPlannerState>())
            .filter { state in
                if let lastDatestamp = state.sortDates.keys.max() {
                    return lastDatestamp < minDatestamp
                }

                if let occurrenceDate = state.recurrenceOccurrenceDate {
                    return occurrenceDate < minDate
                }

                return false
            }

        guard !pastStates.isEmpty else { return }

        let liveOccurrences: Set<EkEventOccurrenceKey> =
            authorization == .fullAccess
            ? liveEkEventOccurrences(
                from: minStartOfDay,
                through: maxStartOfDay,
                calendarStore: calendarStore
            )
            : []

        for state in pastStates {
            let key = EkEventOccurrenceKey(
                externalIdentifier: state.externalIdentifier,
                occurrenceDate: state.recurrenceOccurrenceDate
            )

            if !liveOccurrences.contains(key) {
                delete(state)
            }
        }
    }

    /// Every calendar event occurrence that overlaps the planner bounds, in any calendar.
    /// Note: Hidden calendars are included, since their states are kept for when they're shown again.
    private func liveEkEventOccurrences(
        from minStartOfDay: DateInRegion,
        through maxStartOfDay: DateInRegion,
        calendarStore: CalendarStore
    ) -> Set<EkEventOccurrenceKey> {
        let calendars = calendarStore.eventCalendars()
        guard !calendars.isEmpty else { return [] }

        var occurrences: Set<EkEventOccurrenceKey> = []
        var chunkStart = minStartOfDay
        let end = maxStartOfDay + 1.days

        // EventKit only searches up to four years at a time, so the bounds are read a year at a time.
        while chunkStart < end {
            let chunkEnd = min(chunkStart + 1.years, end)

            for ekEvent in calendarStore.events(
                in: DateInterval(start: chunkStart.date, end: chunkEnd.date),
                calendars: calendars
            ) {
                guard let externalIdentifier = ekEvent.calendarItemExternalIdentifier
                else { continue }

                occurrences.insert(
                    EkEventOccurrenceKey(
                        externalIdentifier: externalIdentifier,
                        occurrenceDate: ekEvent.occurrenceDate
                    )
                )
            }

            chunkStart = chunkEnd
        }

        return occurrences
    }

    private func deleteExpiredRoutineEventPlannerStates(
        minStartOfDay: DateInRegion
    ) throws {
        let minDatestamp = minStartOfDay.datestamp

        // Note: Only occurrences generated before the cutoff can be in a planner before it.
        // Customized ones may have moved later, which `isPast` checks.
        let expiredStates = try fetch(
            FetchDescriptor<RoutineEventPlannerState>(
                predicate: #Predicate<RoutineEventPlannerState> {
                    $0.originDatestamp < minDatestamp
                }
            )
        ).filter {
            $0.isPast(todayStartOfDay: minStartOfDay)
        }

        for state in expiredStates {
            delete(state)
        }
    }

    /// Deletes series that never appear on or after the cutoff day, and prunes the versions of
    /// remaining series that ended before it.
    ///
    /// Note: A series that still has a shown planner state is kept, since states without a series are
    /// hidden (ex: an occurrence generated before the cutoff, then moved after it).
    private func deleteEndedRoutineEventSeries(minDatestamp: String) throws {
        for series in try fetch(FetchDescriptor<RoutineEventSeries>()) {
            let versions = series.safeVersions

            // Note: A series without versions may still be arriving from CloudKit.
            guard !versions.isEmpty else { continue }

            let endedVersions = versions.filter {
                guard let endDatestamp = $0.endDatestamp else { return false }
                return endDatestamp <= minDatestamp
            }

            let hasShownStates = series.safePlannerStates.contains {
                !$0.isDeleted
            }

            if endedVersions.count == versions.count && !hasShownStates {
                // Note: Cascades to the versions and placements.
                delete(series)
                continue
            }

            for version in endedVersions {
                delete(version)
            }
        }
    }

    /// Planners within a trip are kept until the whole trip has passed, since the trip counts its days
    /// from its first planner.
    private func deleteExpiredTripsAndPlanners(minDatestamp: String) throws {
        let expiredPlanners = try fetch(
            FetchDescriptor<Planner>(
                predicate: #Predicate<Planner> {
                    $0.datestamp < minDatestamp
                }
            )
        ).filter {
            guard let trip = $0.trip else { return true }
            return trip.lastDatestamp < minDatestamp
        }

        for planner in expiredPlanners {
            delete(planner)
        }

        let expiredTrips = try fetch(
            FetchDescriptor<Trip>(
                predicate: #Predicate<Trip> {
                    $0.lastDatestamp < minDatestamp
                }
            )
        )

        for trip in expiredTrips {
            delete(trip)
        }
    }

    private func deleteExpiredWeather(minDate: Date) throws {
        let expiredWeather = try fetch(
            FetchDescriptor<PlannerWeather>(
                predicate: #Predicate<PlannerWeather> {
                    $0.startOfDay < minDate
                }
            )
        )

        for weather in expiredWeather {
            delete(weather)
        }
    }

    /// Runs last, so locations left unused by the steps above are deleted too.
    /// Note: Deleted models stay in relationship arrays until the context saves.
    private func deleteOrphanedLocations() throws {
        let orphanedLocations = try fetch(
            FetchDescriptor<Location>(
                predicate: #Predicate<Location> {
                    $0.settings == nil
                }
            )
        ).filter {
            $0.safeTrips.allSatisfy(\.isDeleted)
                && $0.safePlanners.allSatisfy(\.isDeleted)
                && $0.safePlannerEvents.allSatisfy(\.isDeleted)
                && $0.safeRoutineEventPlannerStates.allSatisfy(\.isDeleted)
        }

        for location in orphanedLocations {
            delete(location)
        }
    }
}

// MARK: - Occurrence Key

/// Identifies a calendar event occurrence the same way `EkEventPlannerState` does.
private struct EkEventOccurrenceKey: Hashable {
    let externalIdentifier: String
    let occurrenceDate: Date?
}
