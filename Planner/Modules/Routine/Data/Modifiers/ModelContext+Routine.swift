//
//  ModelContext+Routine.swift
//  Planner
//
//  Created by Alex Green on 4/5/26.
//

import EventKit
import SwiftData
import SwiftDate

extension ModelContext {
    static let baseRoutineDate =
        DateInRegion("2000-06-06", region: .UTC)?
        .dateAtStartOf(.day)

    // MARK: - ENSURE / DEDUPLICATION

    @MainActor
    func ensureRoutines() {
        do {
            let existingRoutines = try fetch(
                FetchDescriptor<Routine>()
            )

            let routinesByWeekday = Dictionary(
                grouping: existingRoutines,
                by: \.weekdayRawValue
            )

            var didModify = false

            for weekday in Weekday.allCases {
                let routines = routinesByWeekday[weekday.rawValue] ?? []

                switch routines.count {
                case 0:
                    insert(
                        Routine(weekdayRawValue: weekday.rawValue)
                    )
                    
                    didModify = true

                    break

                case 1:
                    break

                default:
                    deduplicateRoutine(routines: routines)
                    
                    didModify = true
                }
            }

            if didModify {
                safeSave("ModelContext+Routine ensureRoutines")
            }
        } catch {
            assertionFailure(
                "ERROR ModelContext+Routine ensureRoutines: \(error)"
            )
        }
    }

    @MainActor
    private func deduplicateRoutine(
        routines: [Routine]
    ) {
        guard let merged = routines.first else {
            return
        }

        for routine in routines.dropFirst() {
            // Merge routine events.
            for routineEvent in routine.safeRoutineEvents {
                merged.routineEvents.safeAppend(routineEvent)
                routineEvent.routine = merged
            }

            // Merge planners.
            for planner in routine.safePlanners {
                merged.planners.safeAppend(planner)
                planner.routine = merged
            }

            routine.routineEvents = nil
            routine.planners = nil

            delete(routine)
        }
    }

    // MARK: - READ

    @MainActor
    func getSortedRoutineEvents(
        for routine: Routine,
        excluding: Set<UUID> = [],
        reversed: Bool = false
    ) -> [RoutineEvent] {
        do {
            return try fetch(
                FetchDescriptor<RoutineEvent>(
                    predicate:
                        RoutineEvent.routineEvents(
                            for: routine,
                            excluding: excluding
                        ),
                    sortBy: [
                        SortDescriptor(
                            \RoutineEvent.sortDate,
                            order: reversed ? .reverse : .forward
                        )
                    ]
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+Routine getSortedRoutineEvents: \(error)"
            )
        }

        return []
    }

    @MainActor
    func getRoutine(
        for weekdayRawValue: String
    ) -> Routine? {
        do {
            return try fetch(
                FetchDescriptor<Routine>(
                    predicate: Routine.routines(
                        for: weekdayRawValue
                    )
                )
            ).first
        } catch {
            assertionFailure(
                "ERROR ModelContext+Routine getRoutine: \(error)"
            )
        }

        return nil
    }

    @MainActor
    func deleteCalendarEvents(
        externalIds: Set<String>,
        onOrAfter: DateInRegion,
        ekEventStore: EKEventStore
    ) {
        let deletedIds = ekEventStore.attemptDeleteEvents(
            externalIdentifiers: externalIds,
            onOrAfter: onOrAfter.date
        )

        if !deletedIds.isEmpty {
            deleteCalendarRecords(
                externalIds: deletedIds,
                onOrAfter: onOrAfter.date
            )
        }
    }
}
