//
//  ModelContext+ChecklistItem.swift
//  Planner
//
//  Created by Alex Green on 2/12/26.
//

import SwiftData
import SwiftUI

extension ModelContext {
    // MARK: - ENSURE

    @MainActor
    func ensureRootFolder() {
        let rootFolders: [ChecklistItem]

        do {
            rootFolders = try fetch(
                FetchDescriptor(
                    predicate: ChecklistItem.rootFolders
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+ChecklistItem ensureRootFolder: \(error)"
            )
            return
        }

        switch rootFolders.count {
        case 0:
            insert(
                ChecklistItem(
                    title: "Checklists",
                    type: .folder
                )
            )

            safeSave("ModelContext+ChecklistItem ensureRootFolder")

        case 1:
            break

        default:
            deduplicateRootFolder(rootFolders: rootFolders)
        }
    }

    @MainActor
    private func deduplicateRootFolder(
        rootFolders: [ChecklistItem]
    ) {
        guard let merged = rootFolders.first else {
            return
        }

        for folder in rootFolders.dropFirst() {

            // Merge items.
            for item in folder.safeItems {
                merged.items.safeAppend(item)
                item.parent = merged
            }

            folder.items = nil

            delete(folder)
        }

        safeSave("ModelContext+ChecklistItem deduplicateRootFolder")
    }

    // MARK: - CREATE

    @MainActor
    func createChecklistItem(
        at index: Int,
        in sortedItems: [ChecklistItem],
        parent: ChecklistItem
    ) -> UUID {
        let sortIndex = generateSortIndex(
            index: index,
            sortedItems: sortedItems
        )

        let newItem = ChecklistItem(
            type: .item,
            sortIndex: sortIndex,
            parent: parent
        )

        insert(newItem)

        return newItem.stableId

        // Note: Don't save the context here.
        // It can cause flickered duplicates in the list.
    }

    // MARK: - UPDATE

    @MainActor
    func saveChecklistItem(
        sourceItem: ChecklistItem?,
        parentItem: ChecklistItem?,
        sortedSiblingItems: [ChecklistItem]?,
        draft: DraftChecklistItem
    ) {
        if let sourceItem {
            // Edit existing item.
            draft.commit(to: sourceItem)

        } else if let parentItem, let sortedSiblingItems {

            let sortIndex = generateSortIndex(
                index: 0,
                sortedItems: sortedSiblingItems
            )

            // Create new item.
            insert(
                ChecklistItem(
                    draft: draft,
                    sortIndex: sortIndex,
                    parent: parentItem
                )
            )
        }

        safeSave("ModelContext+ChecklistItem updateChecklistItem")
    }

    @MainActor
    func handleChecklistItemChange(
        item: ChecklistItem
    ) {
        if let (value, updatedText) = item.title.extractValue(),
            !updatedText.isEmpty
        {
            // MARK: Title has a value.
            item.title = updatedText
            item.value = value
        }

        safeSave("ModelContext+ChecklistItem handleChecklistItemChange")
    }

    @MainActor
    func moveChecklistItem(
        /// The initial index within sortedPendingItems.
        initialIndex: Int,
        /// The target index within sortedItems.
        targetIndex: Int,
        /// Only provide this when item was moved within a list that is a subset of a larger list.
        /// Example: Folders do not need to pass this. Folder items are never pending.
        sortedPendingItems: [ChecklistItem]? = nil,
        sortedItems: [ChecklistItem]
    ) {
        let sourceItems = sortedPendingItems ?? sortedItems

        let movedItem = sourceItems[initialIndex]
        movedItem.sortIndex = generateSortIndex(
            index: targetIndex,
            sortedItems: sortedItems
        )

        safeSave("ModelContext+ChecklistItem moveChecklistItem")
    }

    @MainActor
    func transferChecklistItems(
        _ items: [ChecklistItem],
        into destination: ChecklistItem
    ) {
        do {
            try transaction {
                let sortedDestinationItems = destination.safeItems.sorted {
                    $0.sortIndex < $1.sortIndex
                }

                // Preserve the items' relative order.
                let sortedItemsToMove = items.sorted {
                    $0.sortIndex < $1.sortIndex
                }

                // Add all items to the top of the new list in one pass.
                let sortIndices = generateSortIndices(
                    count: sortedItemsToMove.count,
                    index: 0,
                    sortedItems: sortedDestinationItems
                )

                for (item, sortIndex) in zip(sortedItemsToMove, sortIndices) {
                    item.sortIndex = sortIndex

                    // Note: Assign both references of the relationship.
                    // Otherwise the item may be lost.
                    destination.items?.append(item)
                    item.parent = destination
                }
            }
        } catch {
            assertionFailure(
                "ERROR ModelContext+ChecklistItem transferChecklistItems transaction: \(error)"
            )
            return
        }

        safeSave("ModelContext+ChecklistItem transferChecklistItems")
    }
}

// MARK: - Helpers

@MainActor
private func generateSortIndex(
    index: Int,
    // May or may not contain the item being placed.
    sortedItems: [ChecklistItem]
) -> Double {
    generateSortIndices(
        count: 1,
        index: index,
        sortedItems: sortedItems
    )[0]
}

/// Generates evenly spaced, ascending sort indices for several items inserted together at the same index.
@MainActor
private func generateSortIndices(
    count: Int,
    index: Int,
    // Should not contain the items being placed.
    sortedItems: [ChecklistItem]
) -> [Double] {
    guard count > 0 else { return [] }

    let index = min(max(index, 0), sortedItems.count)

    if index == sortedItems.count {
        // Append after the last item (or start fresh in an empty list).
        let base = sortedItems.last?.sortIndex ?? 0
        return (1...count).map {
            base + ChecklistsData.SORT_INDEX_SPACING * Double($0)
        }
    }

    func bounds() -> (before: Double, after: Double) {
        (
            index == 0 ? 0 : sortedItems[index - 1].sortIndex,
            sortedItems[index].sortIndex
        )
    }

    var (before, after) = bounds()
    var interval = (after - before) / Double(count + 1)

    if interval < ChecklistsData.MINIMUM_SORT_INDEX_GAP {
        normalizeSortIndices(items: sortedItems)

        (before, after) = bounds()
        interval = (after - before) / Double(count + 1)
    }

    return (1...count).map { before + interval * Double($0) }
}

@MainActor
private func normalizeSortIndices(items: [ChecklistItem]) {
    for (i, item) in items.enumerated() {
        item.sortIndex =
            ChecklistsData.SORT_INDEX_SPACING * Double(i + 1)
    }
}
