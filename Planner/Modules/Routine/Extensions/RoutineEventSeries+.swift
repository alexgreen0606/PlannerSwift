//
//  RoutineEventSeries+.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation

extension RoutineEventSeries {
    var safeVersions: [RoutineEventVersion] {
        versions ?? []
    }

    var safePlacements: [RoutineEventPlacement] {
        placements ?? []
    }

    var safePlannerStates: [RoutineEventPlannerState] {
        plannerStates ?? []
    }

    // MARK: - Lookup

    /// The content of the series on the given day.
    func version(on datestamp: String) -> RoutineEventVersion? {
        // Note: Ranges should never overlap, but synced conflicts can produce overlaps.
        // Prefer the most recently started version.
        safeVersions
            .filter { $0.isActive(on: datestamp) }
            .max { $0.startDatestamp < $1.startDatestamp }
    }

    /// The series' position within the given weekday's routine.
    /// Note: Exists regardless of whether the series currently appears on the weekday.
    func placement(for weekday: Weekday) -> RoutineEventPlacement? {
        // Note: Synced conflicts can produce duplicates. Prefer the earliest position.
        safePlacements
            .filter { $0.weekdayRawValue == weekday.rawValue }
            .min { $0.sortDate < $1.sortDate }
    }

    /// The weekdays the series appears on as of the given day.
    func weekdays(on datestamp: String) -> Set<Weekday> {
        version(on: datestamp)?.weekdays ?? []
    }

    /// True when the series appears in the given weekday's routine on the given day.
    func appears(on weekday: Weekday, on datestamp: String) -> Bool {
        version(on: datestamp)?.includes(weekday) ?? false
    }

    /// True when the series generates an occurrence on the given day.
    func occurs(on datestamp: String) -> Bool {
        guard let weekday = Weekday.forDatestamp(datestamp) else {
            return false
        }

        return appears(on: weekday, on: datestamp)
    }

    /// The planner state of the occurrence the series generated on the given day.
    func plannerState(
        on originDatestamp: String
    ) -> RoutineEventPlannerState? {
        // Note: Synced conflicts can produce duplicates. Prefer a customized state, since it
        // holds the most user data.
        let matches = safePlannerStates.filter {
            $0.originDatestamp == originDatestamp
        }

        return matches.first(where: \.isCustomized) ?? matches.first
    }

    /// Weekdays the series appears on as of the given day that don't have a position yet.
    /// The caller must create a placement for each before the series can be shown in that routine.
    func weekdaysMissingPlacement(on datestamp: String) -> Set<Weekday> {
        weekdays(on: datestamp).filter { placement(for: $0) == nil }
    }

    // MARK: - Version Splitting

    /// The version to edit today. If the active version already applied to a past day,
    /// it is ended and a new version starting today is returned.
    ///
    /// Note: Only call this once a change is certain, otherwise empty versions are created.
    func editableVersion(on todaystamp: String) -> RoutineEventVersion? {
        guard let version = version(on: todaystamp) else {
            return nil
        }

        guard version.requiresSplit(toEditOn: todaystamp) else {
            return version
        }

        let newVersion = RoutineEventVersion(
            splitFrom: version,
            startDatestamp: todaystamp
        )

        version.endDatestamp = todaystamp

        return newVersion
    }
}
