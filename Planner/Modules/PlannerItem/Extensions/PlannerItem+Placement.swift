//
//  PlannerItem+Placement.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

extension PlannerItem {
    /// Where a planner places an item that needs a position.
    enum Placement {
        /// At the top of the planner. Used for items that are new to the planner.
        case top
        /// Near the occurrence's routine siblings, otherwise at the bottom of the planner.
        case nearRoutineSiblings
    }

    /// How the item's planner must place it. Nil when the item already has a valid position.
    ///
    /// An item needs a position when its planner has none for it (new items, and items that moved
    /// in from another planner, in or outside the app). Generic routine occurrences are also placed
    /// again when their series moves within its routine.
    func placement(todaystamp: String) -> Placement? {
        guard let datestamp = startOfDay?.datestamp else { return nil }

        guard case .routineEvent(let occurrence) = source else {
            return positionedModel?.sortDate(in: datestamp) == nil ? .top : nil
        }

        guard let state = occurrence.currentState,
            state.sortDate(in: datestamp) != nil
        else {
            // Customized occurrences follow the planner event rules, since they may have moved
            // in from another planner.
            let isCustomized = occurrence.currentState?.isCustomized ?? false
            return isCustomized ? .top : .nearRoutineSiblings
        }

        return occurrence.hasMovedInRoutineSincePlaced(todaystamp: todaystamp)
            ? .nearRoutineSiblings
            : nil
    }
}
