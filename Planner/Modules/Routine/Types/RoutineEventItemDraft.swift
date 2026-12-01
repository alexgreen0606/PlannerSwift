//
//  RoutineEventItemDraft.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation

/// An in-memory editing buffer for a `RoutineEventItem` being edited inline in a list.
///
/// Drafts are owned by `ListEngine` (keyed by the series' `stableId`) so they survive row
/// re-creation while editing. Full edits happen through `DraftRoutineEventSeries`.
@Observable
final class RoutineEventItemDraft: ListItemDraft {
    var title: String = ""

    init(item: RoutineEventItem) {
        sync(from: item)
    }

    /// Updates this draft to match the item.
    func sync(from item: RoutineEventItem) {
        title = item.title
    }

    /// Updates the item to match this draft.
    func commit(to item: RoutineEventItem) {
        commitTitle(to: item)
    }

    /// Special handler called before creating new items.
    func commitTitle(to item: RoutineEventItem) {
        let trimmedTitle = title.trimmed

        // Note: Only split the version when the title actually changed.
        guard trimmedTitle != item.title,
            let version = item.series.editableVersion(on: item.todaystamp)
        else {
            return
        }

        version.title = trimmedTitle
    }
}
