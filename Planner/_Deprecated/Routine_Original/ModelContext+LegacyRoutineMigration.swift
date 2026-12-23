//
//  ModelContext+LegacyRoutineMigration.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation
import SwiftData
import SwiftDate

extension ModelContext {
    /// Converts legacy routines (`RoutineEventContext`, its per-weekday `RoutineEvent`s, and their
    /// copied `PlannerEvent` records) into routine event series and planner states, then deletes them.
    ///
    /// | Legacy data | New data |
    /// |---|---|
    /// | `RoutineEventContext` | `RoutineEventSeries` (same `stableId`) and one `RoutineEventVersion` starting today |
    /// | `RoutineEvent` | `RoutineEventPlacement` (weekday and `sortDate`) |
    /// | Copy in a past planner | Customized state (history is frozen exactly as it was) |
    /// | Copy from today onward, unchanged | Uncustomized state (position, completion, flag) |
    /// | Copy from today onward, edited or moved | Customized state |
    /// | Record whose copy was deleted | Removed state |
    /// | Copy linked to an `EKEventContext` | State hidden behind the calendar event. The copy is detached and
    ///   left for `migrateLegacyEkEventPlannerEvents`. |
    ///
    /// Past occurrences are carried entirely by their states, since the legacy weekday history can't be
    /// rebuilt. The version starts today, so no new occurrences appear in past planners.
    ///
    /// Idempotent: once no legacy routine events remain, this is a single empty fetch. It is intentionally
    /// run on every launch (and after every CloudKit import) rather than gated behind a flag, because
    /// CloudKit can deliver legacy records after the first run (fresh installs, or devices still running
    /// an older build).
    ///
    /// Must run before `migrateLegacyEkEventPlannerEvents`, so calendar-linked copies are detached first.
    ///
    /// Remove along with `Routine`, `RoutineEvent`, `RoutineEventContext`, and `RoutineEventRecordContext`
    /// once every device has migrated.
    @MainActor
    func migrateLegacyRoutines(
        todayStartOfDay: DateInRegion,
        settings: Settings
    ) {
        let legacyContexts: [RoutineEventContext]
        do {
            legacyContexts = try fetch(FetchDescriptor<RoutineEventContext>())
        } catch {
            assertionFailure(
                "ERROR ModelContext+LegacyRoutineMigration migrateLegacyRoutines \(error)"
            )
            return
        }

        guard !legacyContexts.isEmpty else { return }

        let todaystamp = todayStartOfDay.datestamp

        // Note: A routine event without any weekdays may still be arriving from CloudKit (ex: the app
        // closed mid-import). Migrating it now would delete it with its weekdays lost.
        for context in legacyContexts
        where context.safeRoutineEvents.contains(where: { $0.routine != nil }) {
            let series = ensureMigratedRoutineEventSeries(
                for: context,
                todaystamp: todaystamp
            )

            migrateLegacyRoutineEventRecords(
                of: context,
                to: series,
                todaystamp: todaystamp,
                settings: settings
            )

            // Note: Cascades to the RoutineEvents, their records, and any copies still attached.
            delete(context)
        }

        safeSave("ModelContext+LegacyRoutineMigration migrateLegacyRoutines")
    }

    // MARK: - Series

    /// Finds the series already migrated from the context (by an earlier run, or on another device),
    /// otherwise creates it.
    @MainActor
    private func ensureMigratedRoutineEventSeries(
        for context: RoutineEventContext,
        todaystamp: String
    ) -> RoutineEventSeries {
        let stableId = context.stableId

        var descriptor = FetchDescriptor<RoutineEventSeries>(
            predicate: #Predicate { $0.stableId == stableId }
        )
        descriptor.fetchLimit = 1

        let series: RoutineEventSeries

        if let existing = try? fetch(descriptor).first {
            series = existing
        } else {
            series = RoutineEventSeries()
            series.stableId = stableId
            insert(series)
        }

        // Note: Legacy routine events without a routine have no weekday, and are dropped.
        let weekdaysAndSortDates: [(Weekday, Date)] = context.safeRoutineEvents
            .compactMap { routineEvent in
                guard
                    let rawValue = routineEvent.routine?.weekdayRawValue,
                    let weekday = Weekday(rawValue: rawValue)
                else { return nil }

                return (weekday, routineEvent.sortDate)
            }

        if series.safeVersions.isEmpty {
            _ = RoutineEventVersion(
                series: series,
                title: context.title.trimmed,
                notes: context.notes.trimmed,
                time: context.time,
                weekdays: Set(weekdaysAndSortDates.map(\.0)),
                startDatestamp: todaystamp
            )
        }

        for (weekday, sortDate) in weekdaysAndSortDates
        where series.placement(for: weekday) == nil {
            _ = RoutineEventPlacement(
                series: series,
                weekday: weekday,
                sortDate: sortDate
            )
        }

        return series
    }

    // MARK: - Planner States

    @MainActor
    private func migrateLegacyRoutineEventRecords(
        of context: RoutineEventContext,
        to series: RoutineEventSeries,
        todaystamp: String,
        settings: Settings
    ) {
        let records = context.safeRoutineEvents.flatMap(
            \.safeRoutineEventRecordContexts
        )

        // Note: Synced conflicts can produce several records for the same planner. Keep the one
        // holding the most user data.
        let recordsByDatestamp = Dictionary(
            grouping: records.filter { $0.planner != nil },
            by: { $0.planner!.datestamp }
        )

        for (originDatestamp, duplicates) in recordsByDatestamp {
            guard
                let record = duplicates.max(by: {
                    legacyRecordPriority($0) < legacyRecordPriority($1)
                }),
                let planner = record.planner,
                // States created by an earlier run (or another device) take precedence.
                series.plannerState(on: originDatestamp) == nil
            else { continue }

            let originStartOfDay = planner.startOfDay(settings: settings)

            // Note: Has no position yet, so it's placed near its routine siblings.
            let state = RoutineEventPlannerState(
                series: series,
                originDatestamp: originDatestamp
            )
            insert(state)

            guard let plannerEvent = record.plannerEvent else {
                // MARK: The copy was deleted from its planner.

                state.isRemoved = true
                continue
            }

            // Note: The copy's positions were converted by `migrateLegacySortDates`.
            state.sortDates = plannerEvent.sortDates
            state.isCompleted = plannerEvent.isCompleted

            // Keep the copy's position unless the routine event was moved since it was placed.
            if record.syncedSortDateVersion
                == record.routineEvent?.sortDateVersion,
                let weekday = Weekday.forDatestamp(originDatestamp)
            {
                state.placementMoveId = series.placement(for: weekday)?
                    .moveId
            }
            state.isFlagged = plannerEvent.isFlagged

            if let ekEventContext = plannerEvent.eKEventContext {
                // MARK: The copy was converted into a calendar event.

                state.ekEventExternalIdentifier =
                    ekEventContext.calendarItemExternalIdentifier

                // Detach the copy so it isn't cascade-deleted with the record.
                // The calendar migration converts it into an `EkEventPlannerState`.
                record.plannerEvent = nil
                plannerEvent.routineEventRecordContext = nil
                continue
            }

            let isPast = originDatestamp < todaystamp
            let isMoved: Bool = {
                if let time = plannerEvent.time {
                    return !originStartOfDay.includes(startTime: time, endTime: nil)
                }

                return plannerEvent.datestamp != originDatestamp
            }()

            if isPast || isMoved || record.isVariant
                || plannerEvent.location != nil
            {
                // MARK: Freeze the copy's content.

                state.isCustomized = true
                state.title = plannerEvent.title
                state.notes = plannerEvent.notes
                state.time = plannerEvent.time
                state.datestamp =
                    plannerEvent.time == nil
                    ? (plannerEvent.datestamp ?? originDatestamp) : nil
                state.location = plannerEvent.location
            }
        }
    }

    /// Ranks duplicate records for the same planner. Higher holds more user data.
    private func legacyRecordPriority(
        _ record: RoutineEventRecordContext
    ) -> Int {
        guard let plannerEvent = record.plannerEvent else { return 0 }

        var priority = 1

        if plannerEvent.isCompleted { priority += 4 }
        if record.isVariant { priority += 2 }
        if plannerEvent.isFlagged { priority += 1 }

        return priority
    }
}
