//
//  EditorSession.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import Foundation

/// A row's handle for editing its item. Lives as long as the row does.
///
/// Note: Items are often value types that get rebuilt (ex: a `PlannerItem` wrapping a fresh
/// `EKEvent` after an EventKit refetch), so the session never keeps the item it was created with.
/// Its row hands it the latest item and handlers on every render (see `refresh`), so commits always
/// reach the current item.
///
/// Note: Not observable. Rows re-render from the engine's focus state, and the text field binds to
/// the `@Observable` draft directly.
@MainActor
final class EditorSession<Item: ListItem> {
    let itemId: Item.ID

    init(
        item: Item,
        deleteItem: @escaping (Item) -> Void,
        onCommit: ((Item) -> Void)?
    ) {
        self.itemId = item.id
        self.item = item
        self.deleteItem = deleteItem
        self.onCommit = onCommit
    }

    private(set) var item: Item
    private var deleteItem: (Item) -> Void
    private var onCommit: ((Item) -> Void)?

    /// Attached by `ListEngine` when editing begins, so drafts only exist for edited items.
    private(set) var draft: Item.Draft?

    private var hasFinished = false

    var hasEmptyTitle: Bool {
        draft?.title.trimmed.isEmpty ?? false
    }

    func belongs(to itemId: Item.ID) -> Bool {
        self.itemId == itemId
    }

    /// Hands the session the row's latest item and handlers.
    func refresh(
        item: Item,
        deleteItem: @escaping (Item) -> Void,
        onCommit: ((Item) -> Void)?
    ) {
        self.item = item
        self.deleteItem = deleteItem
        self.onCommit = onCommit
    }

    func attach(_ draft: Item.Draft) {
        self.draft = draft
    }

    func invalidate() {
        hasFinished = false
    }

    func finalizeEdit() {
        guard !hasFinished else { return }
        hasFinished = true

        if hasEmptyTitle {
            deleteItem(item)
        } else {
            commitDraft()
        }
    }

    func commit() {
        guard !hasFinished else { return }
        hasFinished = true

        commitDraft()
    }

    /// Special handler called before creating new items.
    func commitTitle() {
        draft?.commitTitle(to: item)
    }

    /// Re-syncs the draft with its item. Called when editing begins so that external changes
    /// (ex: an EventKit update) are never overwritten by a stale draft.
    func syncDraft() {
        draft?.sync(from: item)
    }

    // MARK: - Helpers

    private func commitDraft() {
        guard let draft else { return }

        draft.commit(to: item)
        onCommit?(item)
        draft.sync(from: item)
    }
}
