//
//  ChecklistItem.swift
//  Planner
//
//  Created by Alex Green on 12/14/25.
//

import SwiftData
import SwiftUI

@Model
final class ChecklistItem: nonisolated ListItem {
    typealias Draft = ChecklistItemDraft

    var stableId: UUID = UUID()

    var title: String = ""
    var type: ChecklistItemType = ChecklistItemType.checklist
    var color: ChecklistItemColor = ChecklistItemColor.cyan
    var isCompleted: Bool = false

    /// Should only be non-zero for ChecklistItemType.item
    var value: Decimal = 0.00

    var notes: String = ""
    var month: Int? = nil
    var day: Int? = nil
    var year: Int? = nil

    var financeVariantRawValue: String = ChecklistItemFinanceVariant.none
        .rawValue

    var sortIndex: Double = ChecklistsData.SORT_INDEX_SPACING

    var showCompleted: Bool = false

    var hideToggles: Bool = false

    // MARK: Parent
    var parent: ChecklistItem?

    // MARK: Children
    @Relationship(
        deleteRule: .cascade,
        inverse: \ChecklistItem.parent
    )
    var items: [ChecklistItem]?

    init(
        title: String = "",
        type: ChecklistItemType = .checklist,
        sortIndex: Double = ChecklistsData.SORT_INDEX_SPACING,
        parent: ChecklistItem? = nil
    ) {
        self.title = title
        self.type = type
        self.sortIndex = sortIndex
        self.parent = parent

        parent?.items.safeAppend(self)
    }

    // MARK: Create from a form draft.
    init(
        draft: DraftChecklistItem,
        sortIndex: Double,
        parent: ChecklistItem
    ) {
        title = draft.title.trimmed
        type = draft.type
        color = draft.color
        value = draft.value
        financeVariant = draft.financeVariant
        notes = draft.notes.trimmed
        month = draft.month
        day = draft.day
        year = draft.year
        hideToggles = draft.hideToggles

        self.sortIndex = sortIndex
        self.parent = parent

        parent.items.safeAppend(self)
    }
}

// MARK: - Extension Helpers

extension ChecklistItem {
    /// Keyed by `stableId` (rather than the SwiftData `PersistentIdentifier`) so the ID stays
    /// constant before and after the item's first save.
    nonisolated var id: UUID {
        stableId
    }
}

// MARK: - Draft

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
