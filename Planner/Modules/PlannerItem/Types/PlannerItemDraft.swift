//
//  PlannerItemDraft.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import Foundation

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
