//
//  SortDateGenerator.swift
//  Planner
//
//  Created by Alex Green on 2/19/26.
//

import Foundation
import SwiftDate

/// Generates sort dates that place an item between its neighbors in a day's sorted list.
///
/// Sort dates are sort keys measured in seconds from the start of the day, bounded by the day's end.
/// Domain-specific callers live beside their models (ex: `SortDateGenerator+PlannerItem`).
enum SortDateGenerator {
    @MainActor
    static func generateSortDate<Item>(
        at index: Int,
        /// May or may not contain the item being placed.
        in sortedItems: [Item],
        startOfDay: DateInRegion,
        getSortDate: @MainActor (Item) -> Date,
        setSortDate: @MainActor (Item, Date) -> Void
    ) -> Date {
        generateSortDates(
            count: 1,
            at: index,
            in: sortedItems,
            startOfDay: startOfDay,
            getSortDate: getSortDate,
            setSortDate: setSortDate
        )[0]
    }

    /// Evenly divides the gap at the index into `count + 1` intervals. The returned dates are ascending.
    /// Note: A single item in an empty day is placed at noon.
    @MainActor
    static func generateSortDates<Item>(
        count: Int,
        at index: Int,
        /// Should not contain the items being placed.
        in sortedItems: [Item],
        startOfDay: DateInRegion,
        getSortDate: @MainActor (Item) -> Date,
        setSortDate: @MainActor (Item, Date) -> Void
    ) -> [Date] {
        let dayStart = startOfDay.date
        let dayLength = (startOfDay + 1.days).date.timeIntervalSince(dayStart)

        return SortKeyGenerator.keys(
            count: count,
            at: index,
            in: sortedItems,
            space: .bounded(0, dayLength),
            getKey: { getSortDate($0).timeIntervalSince(dayStart) },
            setKey: { setSortDate($0, dayStart.addingTimeInterval($1)) }
        ).map {
            dayStart.addingTimeInterval($0)
        }
    }

    /// Returns `count` ascending dates evenly spaced strictly between two bounds.
    static func evenlySpacedDates(
        count: Int,
        after lowerBound: Date,
        before upperBound: Date
    ) -> [Date] {
        guard count > 0 else { return [] }

        let interval =
            upperBound.timeIntervalSince(lowerBound) / Double(count + 1)

        return (1...count).map {
            lowerBound.addingTimeInterval(interval * Double($0))
        }
    }
}
