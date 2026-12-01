//
//  ChecklistItemDraft.swift
//  Planner
//
//  Created by Alex Green on 12/14/25.
//

import SwiftData
import SwiftUI

/// An in-memory editing buffer for a `ChecklistItem` being edited inline in a list.
///
/// Drafts are owned by `ListEngine` (keyed by `stableId`) so they survive row re-creation
/// while editing. Full edits happen through `DraftChecklistItem` in `ChecklistItemFormView`.
@Observable
final class ChecklistItemDraft: ListItemDraft {
    var title: String = ""

    init(item: ChecklistItem) {
        sync(from: item)
    }

    /// Updates this draft to match the item.
    func sync(from item: ChecklistItem) {
        title = item.title
    }

    /// Updates the item to match this draft.
    func commit(to item: ChecklistItem) {
        item.title = title.trimmed
    }

    /// Special handler called before creating new items.
    func commitTitle(to item: ChecklistItem) {
        item.title = title.trimmed
    }
}
