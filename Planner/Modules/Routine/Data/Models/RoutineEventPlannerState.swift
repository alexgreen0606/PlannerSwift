//
//  RoutineEventPlannerState.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftData
import SwiftDate

/// Planner-only state for one occurrence of a routine event series.
///
/// Occurrences are generated in memory from the series. A state is lazily created the first time
/// a planner loads an occurrence, to give it a position (matches `EkEventPlannerState`). A state
/// must never be deleted just because it isn't customized: it holds the occurrence's position,
/// and may mark the occurrence as removed.
@Model
final class RoutineEventPlannerState {
    #Index<RoutineEventPlannerState>(
        [\.originDatestamp],
        [\.datestamp],
        [\.time]
    )

    // MARK: - Identity
    // An occurrence is identified by its series and origin day.

    /// The day the series generated the occurrence. Never changes, even when the occurrence moves.
    var originDatestamp: String = ""

    // MARK: Parent
    /// The series that generated the occurrence. Not cascade-deleted, so completed history
    /// survives the series.
    ///
    /// Note: May be nil if the series was deleted, or hasn't been delivered by CloudKit yet.
    /// A state without a series is not shown. A series is only deleted when it never applied to
    /// a past day, and its upcoming states are deleted with it.
    var series: RoutineEventSeries?

    // MARK: - Planner State

    /// Controlled by drag-and-drop. No relation to the occurrence's time.
    var sortDate: Date = Date.now

    /// The series' routine `RoutineEventPlacement.moveId` when the occurrence was last placed.
    /// When the series is moved within its routine, the IDs differ and the occurrence is placed again
    /// near its routine siblings (see `needsRoutinePlacement`).
    var placementMoveId: UUID?

    var isCompleted: Bool = false
    var isFlagged: Bool = false

    /// True when the occurrence was deleted from its planner.
    /// Note: `isDeleted` is reserved by SwiftData.
    var isRemoved: Bool = false

    // MARK: - Customized Content

    /// When false, the occurrence's content comes from the series version active on its origin day,
    /// and the content fields below are ignored.
    /// When true, the content fields below are the occurrence's own copy and never sync again.
    ///
    /// Set on the first edit (including moving the occurrence to another day) and on completion.
    var isCustomized: Bool = false

    var title: String = ""
    var notes: String = ""

    /// An absolute time in the planner's time zone (matches `PlannerEvent.time`).
    var time: Date?

    /// Must be set when `time` is nil (matches `PlannerEvent.datestamp`).
    var datestamp: String?

    /// The calendar event this occurrence was converted into.
    /// When set, the occurrence is hidden and the calendar event is shown in its place.
    var ekEventExternalIdentifier: String?

    // MARK: Sibling
    var location: Location?

    init(
        series: RoutineEventSeries,
        originDatestamp: String,
        /// Near the occurrence's routine siblings in the planner, otherwise at the bottom.
        sortDate: Date
    ) {
        self.originDatestamp = originDatestamp
        self.sortDate = sortDate

        self.series = series
        series.plannerStates.safeAppend(self)
    }
}

// MARK: - Extension Helpers

extension RoutineEventPlannerState {
    /// True when the generated occurrence should not be shown.
    /// Converted occurrences are shown through their calendar event instead.
    var hidesOccurrence: Bool {
        isRemoved || ekEventExternalIdentifier != nil
    }

    // MARK: - Planner Membership

    /// True when the occurrence is shown in the given planner.
    /// Uncustomized occurrences always stay in the planner they were generated in.
    func belongs(toPlannerOn startOfDay: DateInRegion) -> Bool {
        guard isCustomized else {
            return originDatestamp == startOfDay.datestamp
        }

        if let time {
            return time >= startOfDay.date && time < (startOfDay + 1.days).date
        }

        return (datestamp ?? originDatestamp) == startOfDay.datestamp
    }

    /// True when the occurrence is in a planner before today.
    func isPast(todayStartOfDay: DateInRegion) -> Bool {
        guard isCustomized else {
            return originDatestamp < todayStartOfDay.datestamp
        }

        if let time {
            return time < todayStartOfDay.date
        }

        return (datestamp ?? originDatestamp) < todayStartOfDay.datestamp
    }

    // MARK: - Customization

    /// Copies the series content into the state so the occurrence stops syncing with its series.
    /// Call before applying an edit, and on completion. Does nothing if already customized.
    func customize(
        from version: RoutineEventVersion,
        originStartOfDay: DateInRegion
    ) {
        guard !isCustomized else { return }

        isCustomized = true

        title = version.title
        notes = version.notes
        time = version.date(on: originStartOfDay)
        datestamp = time == nil ? originDatestamp : nil
    }

    /// True when the state's customized content is still identical to the version's content
    /// (ex: it was only customized to freeze it on completion).
    func customizedContentMatches(
        _ version: RoutineEventVersion,
        originStartOfDay: DateInRegion
    ) -> Bool {
        guard isCustomized else { return false }

        let versionTime = version.date(on: originStartOfDay)

        return title == version.title
            && notes == version.notes
            && time == versionTime
            && (time != nil || (datestamp ?? originDatestamp) == originDatestamp)
            && location == nil
    }

    /// Returns the occurrence to its series' content. Keeps position, completion, and flag state.
    func revertToRoutine() {
        isCustomized = false

        title = ""
        notes = ""
        time = nil
        datestamp = nil
        location = nil
    }
}
