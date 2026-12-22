//
//  ChecklistItem.swift
//  Planner
//
//  Created by Alex Green on 12/14/25.
//

import SwiftData
import SwiftUI

// Note: Nonisolated, since SwiftData reads its `Identifiable` ID from any thread.
@Model
nonisolated final class ChecklistItem: nonisolated ListItem {
    typealias Draft = ChecklistItemDraft

    var stableId: UUID = UUID()

    /// Used to pick which copy survives deduplication. See `Deduplicatable`.
    var createdAt: Date = Date.distantPast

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

    @MainActor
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
        self.createdAt = Date()

        parent?.items.safeAppend(self)
    }

    // MARK: Create from a form draft.
    @MainActor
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
        self.createdAt = Date()

        parent.items.safeAppend(self)
    }
}

// MARK: - Deduplication

extension ChecklistItem: nonisolated Deduplicatable {
    /// Legacy root folders all share `Date.distantPast`, so fall back to the synced ID.
    nonisolated var deduplicationTiebreaker: String {
        stableId.uuidString
    }
}

// MARK: - Extension Helpers

extension ChecklistItem {
    /// Keyed by `stableId` (rather than the SwiftData `PersistentIdentifier`) so the ID stays
    /// constant before and after the item's first save.
    nonisolated var id: UUID {
        stableId
    }

    var safeItems: [ChecklistItem] {
        items ?? []
    }

    var pathToParent: NavigationPath {
        var reversePath: [ChecklistItem] = []

        // Build the reverse path to the root.
        var pointer: ChecklistItem? = parent
        while let pointerItem = pointer {
            reversePath.append(pointerItem)

            pointer = pointerItem.parent
        }

        // Build the navigation path to self.
        var path = NavigationPath()
        for folder in reversePath.reversed() {
            path.append(folder)
        }

        return path
    }

    /// Determines whether this item or any descendant matches the given type.
    func containsType(
        _ type: ChecklistItemType,
        excluding excludedIds: Set<UUID> = [],
        // An item that should not count as a direct match, though its descendants may still match.
        skipId: UUID? = nil
    ) -> Bool {
        guard !excludedIds.contains(stableId) else {
            return false
        }

        if stableId != skipId, self.type == type {
            return true
        }

        for item in safeItems {
            if item.containsType(
                type,
                excluding: excludedIds,
                skipId: skipId
            ) {
                return true
            }
        }

        return false
    }

    /// Collects all items of a specific type, including this item and all its descendants.
    func items(
        matching type: ChecklistItemType,
        excluding excludedIds: Set<UUID> = [],
        // An item that should not be included, though its descendants can be.
        skipId: UUID?
    ) -> [ChecklistItem] {
        guard !excludedIds.contains(stableId) else {
            return []
        }

        var matches: [ChecklistItem] = []

        if stableId != skipId, self.type == type {
            matches.append(self)
        }

        for item in safeItems {
            matches.append(
                contentsOf: item.items(
                    matching: type,
                    excluding: excludedIds,
                    skipId: skipId
                )
            )
        }

        return matches
    }

    // MARK: Values

    var financeVariant: ChecklistItemFinanceVariant {
        get {
            ChecklistItemFinanceVariant(rawValue: financeVariantRawValue)
                ?? .none
        }
        set {
            financeVariantRawValue = newValue.rawValue
        }
    }

    func positiveSum(completed: Bool = false) -> Decimal {
        switch type {
        case .item:
            guard completed == isCompleted else { return 0 }

            return max(0, value)

        case .folder, .checklist:
            var sum: Decimal = 0.00

            for item in safeItems {
                sum += max(0, item.positiveSum(completed: completed))
            }

            return sum
        }
    }

    func negativeSum(completed: Bool = false) -> Decimal {
        switch type {
        case .item:
            guard completed == isCompleted else { return 0 }

            return min(0, value)

        case .folder, .checklist:
            var sum: Decimal = 0.00

            for item in safeItems {
                sum += min(0, item.negativeSum(completed: completed))
            }

            return sum
        }
    }

    func sum(completed: Bool = false) -> Decimal {
        positiveSum(completed: completed) + negativeSum(completed: completed)
    }
}
