//
//  ModelContext+Planner.swift
//  Planner
//
//  Created by Alex Green on 2/12/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

extension ModelContext {
    // MARK: - DEDUPLICATION

    /// Merges every planner for the datestamp into the oldest one.
    @MainActor
    func deduplicatePlanners(for datestamp: String) {
        let planners: [Planner]

        do {
            planners = try fetch(
                FetchDescriptor<Planner>(
                    predicate: Planner.planners(datestamp: datestamp)
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+Planner deduplicatePlanners: \(error)"
            )
            return
        }

        guard planners.count > 1 else { return }

        deduplicatePlanner(planners: planners)
    }

    @MainActor
    private func deduplicatePlanner(
        planners: [Planner]
    ) {
        let sortedPlanners = planners.sortedOldestFirst

        guard let merged = sortedPlanners.first else {
            return
        }

        // Older copies merge first, so their values win any conflicts.
        for planner in sortedPlanners.dropFirst()
        where planner.datestamp == merged.datestamp {
            // Merge settings.
            if merged.excludeRoutine == nil {
                merged.excludeRoutine = planner.excludeRoutine
            }

            merged.showCompleted = merged.showCompleted || planner.showCompleted

            // Merge locations.
            if let location = planner.location, merged.location == nil {
                merged.location = location
                location.planners.safeAppend(merged)
                planner.location = nil
            }

            // Merge trips.
            if let trip = planner.trip, merged.trip == nil {
                merged.trip = trip
                trip.planners.safeAppend(merged)
                planner.trip = nil
            }

            // MARK: Legacy

            // Merge legacy routines.
            if let routine = planner.routine, merged.routine == nil {
                merged.routine = routine
                routine.planners.safeAppend(merged)
                planner.routine = nil
            }

            // Old approach: keeps legacy routine records (and their edited variants) on the surviving
            // planner, so `migrateLegacyRoutines` can still convert them. Remove along with
            // `_Deprecated/Routine_Original/`.

            // Merge routine records. Only carry over variants.

            let variantsToCarryOver = planner.safeRoutineEventRecordContexts
                .filter(\.isVariant)

            let variantIdsToCarryOver = Set(
                variantsToCarryOver.compactMap {
                    $0.routineEvent?.routineEventContext?.stableId
                }
            )

            // Remove carried variants from old planner.
            planner.routineEventRecordContexts?.removeAll { context in
                guard
                    let id = context.routineEvent?.routineEventContext?.stableId
                else {
                    return false
                }

                return variantIdsToCarryOver.contains(id)
            }

            // Delete conflicting variants from merged.
            for existing in merged.safeRoutineEventRecordContexts {
                if let id = existing.routineEvent?.routineEventContext?
                    .stableId,
                    variantIdsToCarryOver.contains(id)
                {
                    delete(existing)
                }
            }

            // Move variants to merged.
            for context in variantsToCarryOver {
                context.planner = merged
                merged.routineEventRecordContexts.safeAppend(context)
            }

            delete(planner)
        }

        safeSave("ModelContext+Planner deduplicatePlanner")
    }

    // MARK: - CREATE

    private func createPlanner(
        for datestamp: String,
        skipSave: Bool = false
    ) -> Planner {
        let planner = Planner(datestamp: datestamp)

        insert(planner)

        if !skipSave {
            safeSave("ModelContext+Planner createPlanner")
        }

        return planner
    }

    // MARK: - READ

    @MainActor
    func getPlanner(
        for datestamp: String
    ) -> Planner {
        do {
            let planners = try fetch(
                FetchDescriptor<Planner>(
                    predicate: Planner.planners(datestamp: datestamp)
                )
            )

            // Note: Duplicates are merged by `PlannerLoaderView`.
            return planners.survivor ?? createPlanner(for: datestamp)
        } catch {
            return createPlanner(for: datestamp)
        }
    }

    /// Fetches the start of days for all planners that can hold an event with the given absolute point in time.
    /// When no time is given, the datestamp will be used to load that planner and calculate it's start of day.
    @MainActor
    func getSortedPlannerStartOfDays(
        for time: Date?,
        endTime: Date? = nil,
        datestamp: String? = nil,
        settings: Settings
    ) -> [DateInRegion] {
        guard let time else {
            guard let datestamp else {
                return []
            }

            let planner = getPlanner(for: datestamp)

            // Event has no time. Return the start of day for the event's assigned planner.
            return [
                planner.startOfDay(settings: settings)
            ]
        }

        let sortedPossibleDatestamps =
            getSortedPossibleDatestamps(
                for: time,
                ending: endTime
            )

        var sortedStartOfDays: [DateInRegion] = []

        // Gather all planner start of days that contain the event.
        for datestamp in sortedPossibleDatestamps {
            let planner = getPlanner(for: datestamp)

            let startOfDay = planner.startOfDay(settings: settings)

            if startOfDay.includes(startTime: time, endTime: endTime) {
                sortedStartOfDays.append(startOfDay)
            }
        }

        return sortedStartOfDays
    }

    // MARK: - UPDATE

    @MainActor
    func togglePlannerShowCompleted(for planner: Planner) {
        let planner = savedPlanner(for: planner)

        planner.showCompleted.toggle()
        safeSave("ModelContext+Planner togglePlannerShowCompleted")
    }

    @MainActor
    func updatePlannerLocation(
        for planner: Planner,
        to newLocation: Location?
    ) {
        let planner = savedPlanner(for: planner)

        planner.location = newLocation
        safeSave("ModelContext+Planner updatePlannerLocation")
    }

    @MainActor
    func togglePlannerRoutineExclusion(for planner: Planner) {
        let planner = savedPlanner(for: planner)

        planner.excludeRoutine = !planner.safeExcludeRoutine

        if let trip = planner.trip,
            trip.excludeRoutines == planner.excludeRoutine
        {
            // Revert flag back to nil so it inherits the exclusion state from the trip.
            planner.excludeRoutine = nil
        }

        // Note: Planners generate their routine events from the exclusion state. No sync is needed.
        safeSave("ModelContext+Planner togglePlannerRoutineExclusion")
    }

    // MARK: - Helpers

    /// The stored planner to write to. Planners are only stored once a day overrides a default, so
    /// views may show an unsaved stand-in (see `PlannerLoaderView`). Writing to the stand-in would
    /// be lost, so this creates the stored planner first.
    @MainActor
    private func savedPlanner(for planner: Planner) -> Planner {
        guard planner.modelContext == nil else { return planner }

        return getPlanner(for: planner.datestamp)
    }
}
