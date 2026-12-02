//
//  SortDateGenerator+PlannerEvent.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

import Foundation
import SwiftDate

extension SortDateGenerator {
    @MainActor
    static func plannerEventSortDate(
        at index: Int,
        /// May or may not contain the event being placed.
        in sortedEvents: [PlannerEvent],
        startOfDay: DateInRegion
    ) -> Date {
        plannerEventSortDates(
            count: 1,
            at: index,
            in: sortedEvents,
            startOfDay: startOfDay
        )[0]
    }

    /// Generates evenly spaced sort dates for several events inserted together at the same index.
    /// The returned dates are ascending, in the order the events should appear.
    @MainActor
    static func plannerEventSortDates(
        count: Int,
        at index: Int,
        /// Should not contain the events being placed.
        in sortedEvents: [PlannerEvent],
        startOfDay: DateInRegion
    ) -> [Date] {
        generateSortDates(
            count: count,
            at: index,
            in: sortedEvents,
            startOfDay: startOfDay,
            getSortDate: { $0.sortDate },
            setSortDate: { event, sortDate in
                event.sortDate = sortDate
            }
        )
    }
}
