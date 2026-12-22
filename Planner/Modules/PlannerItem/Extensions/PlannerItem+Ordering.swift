//
//  PlannerItem+Ordering.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

import Foundation
import SwiftDate

extension PlannerItem {
    /// Orders items by sortDate. Unplaced routine occurrences all share the end-of-day sortDate,
    /// so ties fall back to their position in the weekday's routine.
    ///
    /// Note: Ignores where unplaced items will be placed. Planner lists use `plannerOrder` instead.
    static func isOrderedBefore(_ lhs: PlannerItem, _ rhs: PlannerItem) -> Bool {
        if lhs.sortDate != rhs.sortDate {
            return lhs.sortDate < rhs.sortDate
        }

        let lhsPlacement = lhs.routineEventOccurrence?.routinePlacement?.sortDate
        let rhsPlacement = rhs.routineEventOccurrence?.routinePlacement?.sortDate

        guard let lhsPlacement, let rhsPlacement else {
            return lhsPlacement == nil && rhsPlacement != nil
        }

        return lhsPlacement < rhsPlacement
    }

    /// The planner's list order. Placed items keep their positions, and items that need one (see
    /// `placement`) are shown where they'll be placed:
    /// - Items new to the planner go together at the top, in `isOrderedBefore` order (chronological
    ///   for calendar events).
    /// - Routine occurrences go next to their nearest routine sibling, in routine order. Without a
    ///   placed sibling, they go to the bottom.
    ///
    /// Read-only, so viewing a planner never writes. Edits that depend on positions save this order
    /// first (see `ModelContext.placePlannerItems`), so the list never jumps when they do.
    static func plannerOrder(
        _ items: [PlannerItem],
        startOfDay: DateInRegion,
        todaystamp: String
    ) -> [PlannerItem] {
        var placedItems: [PlannerItem] = []
        var topItems: [PlannerItem] = []
        var routineItems: [PlannerItem] = []

        for item in items.sorted(by: { isOrderedBefore($0, $1) }) {
            switch item.placement(todaystamp: todaystamp) {
            case nil:
                placedItems.append(item)
            case .top:
                topItems.append(item)
            case .nearRoutineSiblings:
                routineItems.append(item)
            }
        }

        var orderedItems = topItems + placedItems

        guard !routineItems.isEmpty else { return orderedItems }

        let datestamp = startOfDay.datestamp

        guard let weekday = Weekday.forDatestamp(datestamp) else {
            return orderedItems + routineItems
        }

        // The planner's generated occurrences, in the weekday's routine order.
        let routineSortedSeriesIds =
            items
            .compactMap(\.routineEventOccurrence)
            .filter { $0.originDatestamp == datestamp }
            .map(\.series)
            .sorted {
                ($0.placement(for: weekday)?.sortDate ?? .distantFuture)
                    < ($1.placement(for: weekday)?.sortDate ?? .distantFuture)
            }
            .map(\.stableId)

        let routineRanks = Dictionary(
            routineSortedSeriesIds.enumerated().map { ($1, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        func routineRank(_ item: PlannerItem) -> Int {
            item.routineEventOccurrence.flatMap {
                routineRanks[$0.series.stableId]
            } ?? 0
        }

        // Note: Ties keep their `isOrderedBefore` order, so the result is the same on every call.
        let routineSortedItems = routineItems.enumerated()
            .sorted {
                let lhsRank = routineRank($0.element)
                let rhsRank = routineRank($1.element)
                return lhsRank != rhsRank ? lhsRank < rhsRank : $0.offset < $1.offset
            }
            .map(\.element)

        for item in routineSortedItems {
            guard let occurrence = item.routineEventOccurrence else { continue }

            // Note: Earlier occurrences are already in the list, so later ones group with them.
            let index =
                generateNeighborIndex(
                    near: occurrence.series.stableId,
                    in: routineSortedSeriesIds
                ) { siblingSeriesId in
                    orderedItems.firstIndex {
                        guard let sibling = $0.routineEventOccurrence else {
                            return false
                        }

                        return sibling.series.stableId == siblingSeriesId
                            && sibling.originDatestamp
                                == occurrence.originDatestamp
                    }
                } ?? orderedItems.count

            orderedItems.insert(item, at: index)
        }

        return orderedItems
    }
}
