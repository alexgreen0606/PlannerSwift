//
//  ListEngine.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import Observation
import SwiftUI

/// Note: `@Observable`, so each view only re-renders for the properties it actually reads
/// (ex: only fading rows track `fadingOpacity`).
@MainActor
@Observable
final class ListEngine<Item: ListItem> {
    @ObservationIgnored private let toggleState: ListItemToggleState<Item>?
    @ObservationIgnored private let settings: Settings

    init(
        toggleState: ListItemToggleState<Item>? = nil,
        settings: Settings
    ) {
        self.toggleState = toggleState
        self.settings = settings
    }

    deinit {
        toggleTransitionTask?.cancel()
    }

    // Note: Lazy, since views may build throwaway engines (`@State` evaluates its initial value on
    // every init).
    @ObservationIgnored private lazy var feedbackGenerator = UIImpactFeedbackGenerator(
        style: .light
    )
    @ObservationIgnored private var toggleTransitionTask: Task<Void, Never>?

    /// Drafts of the items being edited. Stored here (rather than on the items) so items can be
    /// lightweight value types, and so a draft survives its row being rebuilt mid-edit. Discarded
    /// once editing ends.
    /// Intentionally not observed: drafts are `@Observable` themselves.
    @ObservationIgnored private var drafts: [Item.ID: Item.Draft] = [:]

    /// The item to focus once its row appears (ex: a newly created item).
    var pendingFocusId: Item.ID? = nil {
        didSet {
            // A new item created from a section starts out pinned to it (see `createItem`).
            if let pendingFocusId, let creationSection {
                pinnedItems[pendingFocusId] = PinnedItem(
                    section: creationSection,
                    resumesFade: false
                )
            }
        }
    }

    /// Items held in a section while they're edited, regardless of their toggle state. Released once
    /// editing ends, at which point the item moves to its correct section.
    /// Ex: An item created between two completed items stays in the completed section while its
    /// title is typed, and an item focused while fading out stays in the pending section.
    private(set) var pinnedItems: [Item.ID: PinnedItem] = [:]

    /// The section an item is currently being created from. See `createItem`.
    @ObservationIgnored private var creationSection: ListSection?

    private(set) var activeEditor: EditorSession<Item>?

    /// The editor that just lost focus. Its text field stays mounted until it resigns, so the
    /// keyboard stays open while focus moves between items.
    private(set) var previousEditor: EditorSession<Item>?

    /// Items just completed. They stay in the pending list while they fade out.
    /// Note: Un-completed items move back right away, so they're always editable.
    private(set) var newlyCompletedIds: Set<Item.ID> = []

    private(set) var fadingOpacity: Double = 1

    /// Same as newlyCompletedIds, but waits 1 second before clearing to allow UI to settle.
    private(set) var fadingItemIds: Set<Item.ID> = []

    var isSelectMode: Bool = false
    private(set) var selectedItems: [Item] = []
    private(set) var selectedItemIds: Set<Item.ID> = []

    var isFocused: Bool {
        activeEditor != nil
    }

    var dimWhenSelecting: Color? {
        isSelectMode ? Color.tertiary : nil
    }

    // MARK: - Draft Functions

    /// Returns the item's draft, creating one if needed.
    private func draft(for item: Item) -> Item.Draft {
        if let draft = drafts[item.id] {
            return draft
        }

        let newDraft = Item.Draft(item: item)
        drafts[item.id] = newDraft
        return newDraft
    }

    // MARK: - Focus Control Functions

    func isItemFocused(_ item: Item) -> Bool {
        activeEditor?.belongs(to: item.id) == true
    }

    func wasItemFocused(_ item: Item) -> Bool {
        previousEditor?.belongs(to: item.id) == true
    }

    /// Passes the first responder to this item.
    func beginEditing(_ editor: EditorSession<Item>) {
        editor.attach(draft(for: editor.item))

        if activeEditor?.belongs(to: editor.itemId) != true {
            // Editing a new item. Ensure its draft reflects the latest item data.
            editor.syncDraft()
        }

        pinToCurrentSection(editor.item)

        if activeEditor !== editor {
            editor.invalidate()
        }

        previousEditor = activeEditor
        activeEditor = editor
    }

    /// Finalizes edits once the first responder releases this item.
    func handleEndEditing(_ editor: EditorSession<Item>) {
        let wasDeleted = editor.hasEmptyTitle
        editor.finalizeEdit()

        if previousEditor === editor {
            previousEditor = nil
        }

        if activeEditor === editor {
            activeEditor = nil
        }

        // Note: The item may already be focused again (ex: its row was rebuilt).
        if activeEditor?.belongs(to: editor.itemId) != true {
            drafts[editor.itemId] = nil
            releasePin(for: editor.item, wasDeleted: wasDeleted)
        }
    }

    func blur() {
        // Note: Assigning an observed value notifies its readers, even when it doesn't change. Lists
        // blur when they disappear (ex: swiping between planners), so skip it when nothing is focused.
        guard activeEditor != nil || previousEditor != nil else { return }

        let blurredEditor = activeEditor

        previousEditor = activeEditor
        activeEditor = nil

        // Note: The row normally resigns its text field once it re-renders (see `shouldResign`), but
        // it can miss that update (ex: a row just created from a separator). The text field then
        // keeps the keyboard with nothing focused, and its edit is never committed. Resigns directly
        // on the next turn as a fallback, unless the item was focused again in the meantime.
        // Note: Deferred, so blurring callers finish their own state changes first
        // (ex: `toggleCompletion`).
        if let blurredEditor {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.activeEditor !== blurredEditor else { return }
                blurredEditor.resign()
            }
        }
    }

    func openSheet(for item: Item, open: @escaping () -> Void) {
        if let activeEditor {
            if activeEditor.belongs(to: item.id) {
                /// Force-commit the focused item instead of allowing the blur handler to potentially
                /// delete it.
                activeEditor.commit()
            }

            blur()
        }

        DispatchQueue.main.async {
            open()
        }
    }

    /// New items cannot be created next to empty titles.
    /// This ensures all items in the list have up-to-date titles before evaluating new item creation.
    func commitFocusedItemTitle() {
        activeEditor?.commitTitle()
    }

    // MARK: - Creation Functions

    /// Runs `create`, pinning the item it focuses (via `pendingFocusId`) to `section` until its
    /// editing ends.
    func createItem(in section: ListSection, _ create: () -> Void) {
        creationSection = section
        create()
        creationSection = nil
    }

    // MARK: - Toggle Functions

    func isItemToggled(_ item: Item) -> Bool {
        toggleState?.isToggled(item) ?? false
    }

    func isItemInPendingList(_ item: Item) -> Bool {
        if let pin = pinnedItems[item.id] {
            return pin.section == .pending
        }

        return !isItemToggled(item) || newlyCompletedIds.contains(item.id)
    }

    func isItemInCompletedList(_ item: Item) -> Bool {
        if let pin = pinnedItems[item.id] {
            return pin.section == .completed
        }

        return isItemToggled(item) && !newlyCompletedIds.contains(item.id)
    }

    /// - Parameter instant: Skips the fade-out (ex: when the completed section is visible, so the
    ///   item can move straight to it).
    func toggleItem(_ item: Item, instant: Bool = false) {
        feedbackGenerator.impactOccurred()

        if isSelectMode {
            toggleSelection(item)
        } else {
            toggleCompletion(item, instant: instant)
        }
    }

    func toggleSelectMode() {
        withAnimation {
            if isSelectMode {
                isSelectMode = false
                selectedItemIds = []
                selectedItems = []
            } else {
                blur()
                toggleTransitionTask?.cancel()
                fadingOpacity = 1
                newlyCompletedIds = []
                isSelectMode = true
            }
        }
    }

    func toggleSelectAll(visibleItems: [Item]) {
        feedbackGenerator.impactOccurred()

        if selectedItemIds.count == visibleItems.count {
            selectedItemIds = []
            selectedItems = []
        } else {
            selectedItemIds = Set(visibleItems.map(\.id))
            selectedItems = visibleItems
        }
    }

    /// Replaces the selection wholesale (ex: from a native `List(selection:)` binding), keeping
    /// `selectedItems` in the order items were selected.
    func setSelection(_ ids: Set<Item.ID>, from items: [Item]) {
        guard ids != selectedItemIds else { return }

        feedbackGenerator.impactOccurred()

        let addedIds = ids.subtracting(selectedItemIds)

        selectedItems.removeAll { !ids.contains($0.id) }
        selectedItems.append(contentsOf: items.filter { addedIds.contains($0.id) })
        selectedItemIds = ids
    }

    func clearSelections() {
        selectedItemIds = []
        selectedItems = []
    }

    // MARK: - Helpers

    // MARK: Completed Items

    private func toggleCompletion(_ item: Item, instant: Bool) {
        guard let toggleState else { return }

        if isFocused { blur() }

        if instant {
            // Only this item skips its fade. Others keep fading.
            newlyCompletedIds.remove(item.id)
            fadingItemIds.remove(item.id)
        } else if settings.toggleTransitionDuration != .instant {
            if toggleState.isToggled(item) {
                // Un-completing. Only a still-fading item needs its fade undone. Others are
                // already in the completed list and move straight back to pending.
                if newlyCompletedIds.contains(item.id) {
                    newlyCompletedIds.remove(item.id)
                    fadingItemIds = newlyCompletedIds
                    beginFade()
                }
            } else {
                newlyCompletedIds.insert(item.id)
                fadingItemIds = newlyCompletedIds
                beginFade()
            }
        } else {
            newlyCompletedIds = []
            fadingItemIds = []
        }

        toggleState.setIsToggled(item, !toggleState.isToggled(item))
    }

    // MARK: Pinned Items

    /// Holds the item in the section it's displayed in while it's edited.
    private func pinToCurrentSection(_ item: Item) {
        guard pinnedItems[item.id] == nil else { return }

        let isFading = newlyCompletedIds.contains(item.id)

        pinnedItems[item.id] = PinnedItem(
            section: isItemInPendingList(item) ? .pending : .completed,
            resumesFade: isFading
        )

        if isFading {
            // Stop the fade so the item is fully visible while it's edited.
            newlyCompletedIds.remove(item.id)
            fadingItemIds.remove(item.id)
        }
    }

    /// Lets the item move to its correct section.
    private func releasePin(for item: Item, wasDeleted: Bool) {
        guard let pin = pinnedItems[item.id] else { return }

        // Items interrupted while fading out pick their fade back up, unless they were un-completed.
        let resumesFade =
            pin.resumesFade
            && !wasDeleted
            && isItemToggled(item)
            && settings.toggleTransitionDuration != .instant

        withAnimation {
            pinnedItems[item.id] = nil

            if resumesFade {
                newlyCompletedIds.insert(item.id)
            }
        }

        if resumesFade {
            fadingItemIds = newlyCompletedIds
            beginFade()
        }
    }

    // MARK: Fading Items

    private func beginFade() {
        toggleTransitionTask?.cancel()

        fadingOpacity = 1

        toggleTransitionTask = Task {
            do {
                // Fade items out (500ms delay).
                try await Task.sleep(for: .milliseconds(500))

                withAnimation(
                    .linear(duration: settings.toggleTransitionDuration.seconds)
                ) {
                    self.fadingOpacity = 0
                }

                // Move items to their new list (user-defined delay).
                try await Task.sleep(
                    for: settings.toggleTransitionDuration.duration
                )

                withAnimation {
                    self.newlyCompletedIds = []
                }

                // Display faded items in UI. Allows time for UI filters to update (1 second delay).
                try await Task.sleep(for: .seconds(1))

                self.fadingItemIds = []
            } catch {}
        }
    }

    // MARK: Selected Items

    private func toggleSelection(_ item: Item) {
        if selectedItemIds.contains(item.id) {
            selectedItemIds.remove(item.id)

            if let index = selectedItems.firstIndex(where: {
                $0.id == item.id
            }) {
                selectedItems.remove(at: index)
            }
        } else {
            selectedItemIds.insert(item.id)
            selectedItems.append(item)
        }
    }
}

// MARK: - Pinned Item

struct PinnedItem: Equatable {
    let section: ListSection

    /// Whether the item was fading out when it was pinned.
    let resumesFade: Bool
}
