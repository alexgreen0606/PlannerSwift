//
//  RoutineEventOccurrence.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation
import SwiftData
import SwiftDate

/// One in-memory occurrence of a routine event series in a planner.
///
/// The content comes from the series version active on the origin day, unless the occurrence's
/// planner state is customized.
struct RoutineEventOccurrence {
    let series: RoutineEventSeries

    /// The day the series generated the occurrence.
    let originDatestamp: String

    /// The start of the origin day. Places the version's wall-clock time.
    let originStartOfDay: DateInRegion

    /// Nil until the occurrence is first placed in a planner.
    let state: RoutineEventPlannerState?
}

// MARK: - Extension Helpers

extension RoutineEventOccurrence {
    var version: RoutineEventVersion? {
        series.version(on: originDatestamp)
    }

    /// The series' position within its origin day's weekday routine.
    var routinePlacement: RoutineEventPlacement? {
        guard let weekday = Weekday.forDatestamp(originDatestamp) else {
            return nil
        }

        return series.placement(for: weekday)
    }

    /// True when the occurrence must be placed near its routine siblings: it was never placed, or the
    /// series has moved within its routine since it was placed.
    ///
    /// Matches the legacy routine sync: completed, customized, and past occurrences keep their position.
    func needsRoutinePlacement(todaystamp: String) -> Bool {
        guard let state else { return true }

        return !state.isCompleted
            && !state.isCustomized
            && state.originDatestamp >= todaystamp
            && state.placementMoveId != routinePlacement?.moveId
    }

    private var customizedState: RoutineEventPlannerState? {
        guard let state, state.isCustomized else { return nil }
        return state
    }

    // MARK: Content

    var title: String {
        customizedState?.title ?? version?.title ?? ""
    }

    var notes: String {
        customizedState?.notes ?? version?.notes ?? ""
    }

    var time: Date? {
        if let customizedState {
            return customizedState.time
        }

        return version?.date(on: originStartOfDay)
    }

    /// The day of an untimed occurrence. Nil when the occurrence is timed.
    var datestamp: String? {
        guard time == nil else { return nil }

        return customizedState?.datestamp ?? originDatestamp
    }

    var location: Location? {
        customizedState?.location
    }

    // MARK: Planner State

    var sortDate: Date {
        state?.sortDate ?? Self.unplacedSortDate(on: originStartOfDay)
    }

    var isCompleted: Bool {
        state?.isCompleted ?? false
    }

    var isFlagged: Bool {
        state?.isFlagged ?? false
    }

    /// Sorts an occurrence that hasn't been placed yet to the bottom of its planner.
    static func unplacedSortDate(on startOfDay: DateInRegion) -> Date {
        (startOfDay + 1.days).date.addingTimeInterval(-1)
    }

    // MARK: - Mutation

    /// Returns the occurrence's planner state, creating one if it doesn't exist yet.
    @MainActor
    @discardableResult
    func ensureState(
        /// Used only when a new state must be created.
        sortDate: Date? = nil
    ) -> RoutineEventPlannerState {
        if let state {
            return state
        }

        // Note: The item's state may be stale (ex: created by another loader of this planner).
        if let stored = series.plannerState(on: originDatestamp) {
            return stored
        }

        let newState = RoutineEventPlannerState(
            series: series,
            originDatestamp: originDatestamp,
            sortDate: sortDate ?? self.sortDate
        )
        newState.placementMoveId = routinePlacement?.moveId

        series.modelContext?.insert(newState)

        return newState
    }

    /// Returns the occurrence's planner state with its own copy of the series content,
    /// so edits stop syncing with the series.
    @MainActor
    @discardableResult
    func ensureCustomizedState() -> RoutineEventPlannerState {
        let state = ensureState()

        if let version {
            state.customize(
                from: version,
                originStartOfDay: originStartOfDay
            )
        }

        return state
    }
}
