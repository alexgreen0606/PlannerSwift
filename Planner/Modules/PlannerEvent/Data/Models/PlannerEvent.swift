//
//  PlannerEvent.swift
//  Planner
//
//  Created by Alex Green on 12/1/25.
//

import EventKit
import Foundation
import SwiftData

@Model
final class PlannerEvent {

    var stableId: UUID = UUID()

    var title: String = ""
    var notes: String = ""
    var time: Date?

    var isCompleted: Bool = false
    var isFlagged: Bool = false

    /// Must be set when an event doesn't have a time.
    var datestamp: String?

    /// Controlled by drag-and-drop.
    /// No relation to the event's time.
    var sortDate: Date = Date.now

    // MARK: Sibling
    var location: Location?

    // MARK: Untimed Event
    init(datestamp: String, sortDate: Date) {
        self.datestamp = datestamp
        self.sortDate = sortDate
    }

    // MARK: - Legacy

    // Old approaches. Never read or write these in new code. They stay in the schema so existing CloudKit
    // records still load and the legacy migrations can convert them.
    //
    // - `routineEventRecordContext`: the per-weekday `Routine` copy approach, replaced by
    //   `RoutineEventSeries`. Remove along with `_Deprecated/Routine_Original/`.
    // - `eKEventContext`: calendar events stored as planner events, replaced by `EkEventPlannerState`.
    //   Remove along with `_Deprecated/ListItem_Original/EKEventContext.swift`.

    // MARK: Parent
    var routineEventRecordContext: RoutineEventRecordContext?

    // MARK: Child
    @Relationship(
        deleteRule: .cascade,
        inverse: \EKEventContext.plannerEvent
    )
    var eKEventContext: EKEventContext?
}
