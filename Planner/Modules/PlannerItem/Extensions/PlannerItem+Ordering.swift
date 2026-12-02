//
//  PlannerItem+Ordering.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

extension PlannerItem {
    /// The planner's list order. Use this anywhere planner items are sorted, so every view agrees.
    ///
    /// Orders items by sortDate. Unplaced routine occurrences all share the end-of-day sortDate,
    /// so ties fall back to their position in the weekday's routine.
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
}
