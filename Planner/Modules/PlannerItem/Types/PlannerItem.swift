//
//  PlannerItem.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import Foundation
import SwiftDate

/// The in-memory row model shared by Planner-owned events, EventKit-owned events, and
/// generated routine event occurrences.
struct PlannerItem: ListItem {
    typealias Draft = PlannerItemDraft

    enum Source {
        case plannerEvent(PlannerEvent)
        case ekEvent(event: EKEvent, state: EkEventPlannerState?)
        case routineEvent(RoutineEventOccurrence)
    }

    let id: PlannerItemID
    let source: Source

    /// The start of the planner the item is listed in. The item's position is read from, and
    /// written to, this planner.
    ///
    /// Note: Nil outside a planner list (ex: the calendar month), where the item has no position.
    let startOfDay: DateInRegion?

    init(
        plannerEvent: PlannerEvent,
        startOfDay: DateInRegion?
    ) {
        self.id = .plannerEvent(plannerEvent.stableId)
        self.source = .plannerEvent(plannerEvent)
        self.startOfDay = startOfDay
    }

    init?(
        ekEvent: EKEvent,
        state: EkEventPlannerState?,
        startOfDay: DateInRegion?
    ) {
        guard let identity = EkEventIdentity(ekEvent: ekEvent) else {
            return nil
        }

        self.id = .ekEvent(identity)
        self.source = .ekEvent(event: ekEvent, state: state)
        self.startOfDay = startOfDay
    }

    init(
        routineEventOccurrence occurrence: RoutineEventOccurrence,
        startOfDay: DateInRegion?
    ) {
        self.id = .routineEvent(
            seriesId: occurrence.series.stableId,
            originDatestamp: occurrence.originDatestamp
        )
        self.source = .routineEvent(occurrence)
        self.startOfDay = startOfDay
    }
}

// MARK: - Extension Helpers

extension PlannerItem {
    var title: String {
        switch source {
        case .plannerEvent(let event):
            event.title
        case .ekEvent(let event, state: _):
            event.title ?? ""
        case .routineEvent(let occurrence):
            occurrence.title
        }
    }

    var notes: String {
        switch source {
        case .plannerEvent(let event):
            event.notes
        case .ekEvent(let event, state: _):
            event.notes ?? ""
        case .routineEvent(let occurrence):
            occurrence.notes
        }
    }

    var time: Date? {
        switch source {
        case .plannerEvent(let event):
            event.time
        case .ekEvent(let event, state: _):
            event.startDate
        case .routineEvent(let occurrence):
            occurrence.time
        }
    }

    /// The item's position in its planner. Unplaced items fall back to an approximate position.
    /// Planner lists show them where they'll be placed instead (see `PlannerItem.plannerOrder`).
    var sortDate: Date {
        if let datestamp = startOfDay?.datestamp,
            let sortDate = positionedModel?.sortDate(in: datestamp)
        {
            return sortDate
        }

        switch source {
        case .plannerEvent(let event):
            return event.time ?? startOfDay?.date ?? .distantPast
        case .ekEvent(event: let ekEvent, state: _):
            return ekEvent.startDate
        case .routineEvent(let occurrence):
            // Customized occurrences are placed like planner events (see `placement`).
            if occurrence.currentState?.isCustomized == true {
                return occurrence.time ?? startOfDay?.date ?? .distantPast
            }

            return RoutineEventOccurrence.unplacedSortDate(
                on: startOfDay ?? occurrence.originStartOfDay
            )
        }
    }

    /// The model holding the item's positions. Nil when none exists yet.
    var positionedModel: PlannerPositioned? {
        switch source {
        case .plannerEvent(let event):
            event
        case .ekEvent(event: _, let state):
            state
        case .routineEvent(let occurrence):
            occurrence.currentState
        }
    }

    var isCompleted: Bool {
        switch source {
        case .plannerEvent(let event):
            event.isCompleted
        case .ekEvent(event: _, let state):
            state?.isCompleted ?? false
        case .routineEvent(let occurrence):
            occurrence.isCompleted
        }
    }

    /// Flagging is Planner-only data. Calendar events don't support it.
    var supportsFlagging: Bool {
        switch source {
        case .plannerEvent, .routineEvent:
            true
        case .ekEvent:
            false
        }
    }

    var isFlagged: Bool {
        switch source {
        case .plannerEvent(let event):
            event.isFlagged
        case .ekEvent:
            false
        case .routineEvent(let occurrence):
            occurrence.isFlagged
        }
    }

    var allowsEditing: Bool {
        switch source {
        case .plannerEvent, .routineEvent:
            true
        case .ekEvent(let event, state: _):
            event.calendar.allowsContentModifications
        }
    }

    var isCalendarEvent: Bool {
        switch source {
        case .plannerEvent, .routineEvent:
            false
        case .ekEvent:
            true
        }
    }

    // MARK: Source Easy Access

    var plannerEvent: PlannerEvent? {
        if case .plannerEvent(let event) = source {
            return event
        }

        return nil
    }

    var ekEvent: EKEvent? {
        if case .ekEvent(let event, state: _) = source {
            return event
        }

        return nil
    }

    var ekEventPlannerState: EkEventPlannerState? {
        if case .ekEvent(event: _, let state) = source {
            return state
        }

        return nil
    }

    var routineEventOccurrence: RoutineEventOccurrence? {
        if case .routineEvent(let occurrence) = source {
            return occurrence
        }

        return nil
    }
}
