//
//  PlannerItem.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import Foundation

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

    init(plannerEvent: PlannerEvent) {
        self.id = .plannerEvent(plannerEvent.stableId)
        self.source = .plannerEvent(plannerEvent)
    }

    init?(
        ekEvent: EKEvent,
        state: EkEventPlannerState?
    ) {
        guard let identity = EkEventIdentity(ekEvent: ekEvent) else {
            return nil
        }

        self.id = .ekEvent(identity)
        self.source = .ekEvent(event: ekEvent, state: state)
    }

    init(routineEventOccurrence occurrence: RoutineEventOccurrence) {
        self.id = .routineEvent(
            seriesId: occurrence.series.stableId,
            originDatestamp: occurrence.originDatestamp
        )
        self.source = .routineEvent(occurrence)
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

    var sortDate: Date {
        switch source {
        case .plannerEvent(let event):
            event.sortDate
        case .ekEvent(event: let ekEvent, let state):
            state?.sortDate ?? ekEvent.startDate
        case .routineEvent(let occurrence):
            occurrence.sortDate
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

// MARK: - Draft

/// An in-memory editing buffer for a `PlannerItem`.
///
/// `PlannerItem` is a lightweight struct that wraps a `PlannerEvent`, an `EKEvent`, or a routine
/// event occurrence.
///  Drafts are owned by `ListEngine` (keyed by `PlannerItemID`) so they survive row
///  re-creation while editing.
@Observable
final class PlannerItemDraft: ListItemDraft {
    var title: String = ""
    var isFlagged: Bool = false

    init(item: PlannerItem) {
        sync(from: item)
    }

    /// Updates this draft to match the item.
    func sync(from item: PlannerItem) {
        switch item.source {
        case .plannerEvent(let event):
            title = event.title
            isFlagged = event.isFlagged

        case .ekEvent(let event, state: _):
            title = event.title ?? ""
            isFlagged = false

        case .routineEvent(let occurrence):
            title = occurrence.title
            isFlagged = occurrence.isFlagged
        }
    }

    /// Updates the item to match this draft.
    ///
    /// Note: Routine event occurrences are only customized when their title changes.
    ///
    /// Note: Calendar events are only mutated in memory. Persisting the change to the
    /// `EKEventStore` is the responsibility of the list's `onCommitItem` handler.
    func commit(to item: PlannerItem) {
        let trimmedTitle = title.trimmed

        switch item.source {
        case .plannerEvent(let event):
            event.title = trimmedTitle
            event.isFlagged = isFlagged

        case .ekEvent(let event, state: _):
            guard event.calendar.allowsContentModifications else { return }

            if event.title != trimmedTitle {
                event.title = trimmedTitle
            }

        case .routineEvent(let occurrence):
            commitRoutineEventTitle(trimmedTitle, to: occurrence)

            if isFlagged != occurrence.isFlagged {
                occurrence.ensureState().isFlagged = isFlagged
            }
        }
    }

    /// Special handler called before creating new items.
    func commitTitle(to item: PlannerItem) {
        let trimmedTitle = title.trimmed

        switch item.source {
        case .plannerEvent(let event):
            event.title = trimmedTitle

        case .ekEvent(let event, state: _):
            guard event.calendar.allowsContentModifications else { return }

            if event.title != trimmedTitle {
                event.title = trimmedTitle
            }

        case .routineEvent(let occurrence):
            commitRoutineEventTitle(trimmedTitle, to: occurrence)
        }
    }

    private func commitRoutineEventTitle(
        _ trimmedTitle: String,
        to occurrence: RoutineEventOccurrence
    ) {
        guard trimmedTitle != occurrence.title else { return }

        occurrence.ensureCustomizedState().title = trimmedTitle
    }
}
