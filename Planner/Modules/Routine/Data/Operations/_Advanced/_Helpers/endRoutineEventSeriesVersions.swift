//
//  endRoutineEventSeriesVersions.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import SwiftData

extension ModelContext {
    /// Ends the series as of today. Past days keep showing it. A series that never applied to a past
    /// day, and holds no past planner states, is deleted outright.
    @MainActor
    func endRoutineEventSeriesVersions(
        _ series: RoutineEventSeries,
        todaystamp: String
    )
        -> /// External identifiers of calendar events the deleted occurrences were converted into.
        Set<String>
    {
        let externalCalendarIds = deleteUpcomingRoutineEventPlannerStates(
            for: series,
            todaystamp: todaystamp
        )

        let versions = series.safeVersions

        // Versions that only apply from today onward have no history to protect.
        let upcomingVersions = versions.filter {
            !$0.requiresSplit(toEditOn: todaystamp)
        }

        let pastVersions = versions.filter {
            $0.requiresSplit(toEditOn: todaystamp)
        }

        // Note: Migrated series hold their past occurrences as states, not versions.
        let hasPastStates = series.safePlannerStates.contains {
            $0.originDatestamp < todaystamp
        }

        guard !pastVersions.isEmpty || hasPastStates else {
            // Note: Cascades to the versions and placements.
            delete(series)
            return externalCalendarIds
        }

        for version in upcomingVersions {
            delete(version)
        }

        for version in pastVersions {
            if let endDatestamp = version.endDatestamp,
                endDatestamp <= todaystamp
            {
                continue
            }

            version.endDatestamp = todaystamp
        }

        // Note: Don't save the context.
        // This is only ever called as part of a larger pipeline.

        return externalCalendarIds
    }
}
