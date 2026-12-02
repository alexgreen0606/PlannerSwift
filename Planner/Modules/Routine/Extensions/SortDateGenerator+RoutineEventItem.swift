//
//  SortDateGenerator+RoutineEventItem.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

import Foundation

extension SortDateGenerator {
    @MainActor
    static func routineEventItemSortDate(
        at index: Int,
        /// May or may not contain the item being placed.
        in sortedItems: [RoutineEventItem]
    ) -> Date {
        generateSortDate(
            at: index,
            in: sortedItems,
            startOfDay: RoutineData.BASE_START_OF_DAY,
            getSortDate: { $0.sortDate },
            setSortDate: { item, sortDate in
                item.placement?.sortDate = sortDate
            }
        )
    }
}
