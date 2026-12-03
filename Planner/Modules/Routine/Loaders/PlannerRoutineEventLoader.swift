//
//  PlannerRoutineEventLoader.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import SwiftData
import SwiftDate
import SwiftUI

/// Generates a planner's routine event occurrences and pairs each with its planner state (if any).
///
/// Includes the occurrences the routine generated on the planner's day, and customized
/// occurrences that were moved into the day from another planner.
struct PlannerRoutineEventLoaderView<Content: View>: View {
    private let planner: Planner
    private let startOfDay: DateInRegion
    private let content: ([PlannerItem]) -> Content

    init(
        planner: Planner,
        startOfDay: DateInRegion,
        @ViewBuilder content: @escaping ([PlannerItem]) -> Content
    ) {
        self.planner = planner
        self.startOfDay = startOfDay
        self.content = content

        _activeVersions = Query(
            filter: RoutineEventVersion.versions(
                activeOn: startOfDay.datestamp
            )
        )

        _states = Query(
            filter: RoutineEventPlannerState.plannerStates(on: startOfDay)
        )
    }

    @Query private var activeVersions: [RoutineEventVersion]
    @Query private var states: [RoutineEventPlannerState]

    // MARK: Body

    var body: some View {
        content(
            activeVersions.routineEventItems(
                states: states,
                startOfDay: startOfDay,
                excludeRoutine: planner.safeExcludeRoutine
            )
        )
    }
}

// MARK: - Helpers

// Note: Internal (not private) so unit tests can run the loader's filtering logic.
extension Array where Element == RoutineEventVersion {
    /// Converts the versions active on a planner's day into the planner's routine event items.
    @MainActor
    func routineEventItems(
        states: [RoutineEventPlannerState],
        startOfDay: DateInRegion,
        /// Hides generic occurrences. Modified (customized) and completed occurrences still show.
        excludeRoutine: Bool
    ) -> [PlannerItem] {
        let datestamp = startOfDay.datestamp

        // Note: Synced conflicts can produce duplicate states. Prefer a customized state,
        // since it holds the most user data (matches `RoutineEventSeries.plannerState(on:)`).
        var statesByKey: [OccurrenceKey: RoutineEventPlannerState] = [:]

        for state in states {
            guard let series = state.series else { continue }

            let key = OccurrenceKey(
                seriesId: series.stableId,
                originDatestamp: state.originDatestamp
            )

            if let existing = statesByKey[key], existing.isCustomized {
                continue
            }

            statesByKey[key] = state
        }

        var items: [PlannerItem] = []
        var emittedKeys: Set<OccurrenceKey> = []

        // MARK: Occurrences generated on this day.

        if let weekday = Weekday.forDatestamp(datestamp) {
            var seenSeriesIds: Set<UUID> = []

            for version in self {
                guard let series = version.series,
                    seenSeriesIds.insert(series.stableId).inserted,
                    series.version(on: datestamp)?.includes(weekday) == true
                else { continue }

                let key = OccurrenceKey(
                    seriesId: series.stableId,
                    originDatestamp: datestamp
                )
                let state = statesByKey[key]

                if let state {
                    guard !state.hidesOccurrence,
                        state.belongs(toPlannerOn: startOfDay)
                    else { continue }
                }

                // Excluding hides only generic occurrences. Occurrences the user has modified
                // or completed stay. The states are kept, so including the routine again
                // restores the hidden ones.
                if excludeRoutine,
                    !(state?.isCustomized ?? false),
                    !(state?.isCompleted ?? false)
                {
                    continue
                }

                emittedKeys.insert(key)
                items.append(
                    PlannerItem(
                        routineEventOccurrence: RoutineEventOccurrence(
                            series: series,
                            originDatestamp: datestamp,
                            originStartOfDay: startOfDay,
                            state: state
                        ),
                        startOfDay: startOfDay
                    )
                )
            }
        }

        // MARK: Customized occurrences moved into this day.
        // Note: Also keeps customized occurrences whose series no longer occurs on their origin day.

        for (key, state) in statesByKey {
            guard !emittedKeys.contains(key),
                let series = state.series,
                state.isCustomized,
                !state.hidesOccurrence,
                state.belongs(toPlannerOn: startOfDay)
            else { continue }

            items.append(
                PlannerItem(
                    routineEventOccurrence: RoutineEventOccurrence(
                        series: series,
                        originDatestamp: state.originDatestamp,
                        originStartOfDay: state.originDatestamp.startOfDay(
                            in: startOfDay.region
                        ),
                        state: state
                    ),
                    startOfDay: startOfDay
                )
            )
        }

        return items
    }
}

private struct OccurrenceKey: Hashable {
    let seriesId: UUID
    let originDatestamp: String
}
