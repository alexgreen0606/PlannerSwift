//
//  RoutineEventPlannerState.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftData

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
