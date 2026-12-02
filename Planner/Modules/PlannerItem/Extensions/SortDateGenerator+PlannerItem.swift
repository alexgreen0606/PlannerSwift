//
//  SortDateGenerator+PlannerItem.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

import Foundation
import SwiftData
import SwiftDate

extension SortDateGenerator {
    @MainActor
    static func plannerItemSortDate(
        at index: Int,
        /// May or may not contain the item being placed.
        in sortedItems: [PlannerItem],
        startOfDay: DateInRegion,
        modelContext: ModelContext
    ) -> Date {
        generateSortDate(
            at: index,
            in: sortedItems,
            startOfDay: startOfDay,
            getSortDate: { $0.sortDate },
            setSortDate: { item, sortDate in
                modelContext.setSortDate(sortDate, for: item)
            }
        )
    }

    /// Generates evenly spaced sort dates for several items inserted together at the same index.
    /// The returned dates are ascending, in the order the items should appear.
    @MainActor
    static func plannerItemSortDates(
        count: Int,
        at index: Int,
        /// Should not contain the items being placed.
        in sortedItems: [PlannerItem],
        startOfDay: DateInRegion,
        modelContext: ModelContext
    ) -> [Date] {
        generateSortDates(
            count: count,
            at: index,
            in: sortedItems,
            startOfDay: startOfDay,
            getSortDate: { $0.sortDate },
            setSortDate: { item, sortDate in
                modelContext.setSortDate(sortDate, for: item)
            }
        )
    }
}
