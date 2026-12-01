//
//  DraftChecklistItem.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation

/// The editing buffer for `ChecklistItemFormView`.
struct DraftChecklistItem {
    var title: String = ""
    var type: ChecklistItemType = .checklist
    var color: ChecklistItemColor = .accent
    var notes: String = ""
    var month: Int? = nil
    var day: Int? = nil
    var year: Int? = nil
    var financeVariant: ChecklistItemFinanceVariant = .none
    var hideToggles: Bool = false

    /// The absolute value in cents. Used for form currency fields.
    var valueInt: Int = 0

    /// Used for form currency fields. (1 is positive, -1 is negative)
    var valueSign: Int = 1

    /// Creates a draft for a brand new item.
    init() {}

    /// Builds a draft from an existing item.
    init(item: ChecklistItem) {
        title = item.title
        type = item.type
        color = item.color
        notes = item.notes.trimmed
        month = item.month
        day = item.day
        year = item.year
        financeVariant = item.financeVariant
        hideToggles = item.hideToggles

        valueInt = NSDecimalNumber(decimal: abs(item.value) * 100).intValue
        valueSign = item.value < 0 ? -1 : 1
    }
}

// MARK: - Extension Helpers

extension DraftChecklistItem {
    var value: Decimal {
        Decimal(valueInt) / 100 * Decimal(valueSign)
    }

    /// Updates the item to match this draft.
    func commit(to item: ChecklistItem) {
        item.title = title.trimmed
        item.type = type
        item.color = color
        item.value = value
        item.financeVariant = financeVariant
        item.notes = notes.trimmed
        item.month = month
        item.day = day
        item.year = year
        item.hideToggles = hideToggles
    }
}
