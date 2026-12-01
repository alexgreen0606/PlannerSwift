//
//  SortDateGenerator.swift
//  Planner
//
//  Created by Alex Green on 2/19/26.
//

import SwiftData
import SwiftDate
import SwiftUI

/// Generates sort dates that place an event between its neighbors in a sorted list.
enum SortDateGenerator {
    private static let MINIMUM_SECONDS_GAP = 0.0001

    // MARK: Planner Item Caller
    @MainActor
    static func plannerItemSortDate(
        at index: Int,
        /// May or may not contain the event being placed.
        in sortedItems: [PlannerItem],
        startOfDay: DateInRegion,
        modelContext: ModelContext
    ) -> Date {
        generateSortDate(
            at: index,
            in: sortedItems,
            startOfDay: startOfDay,
            getSortDate: {
                $0.sortDate
            },
            setSortDate: { event, sortDate in
                modelContext.setSortDate(sortDate, for: event)
            }
        )
    }

    // MARK: Bulk Planner Item Caller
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
            getSortDate: {
                $0.sortDate
            },
            setSortDate: { event, sortDate in
                modelContext.setSortDate(sortDate, for: event)
            }
        )
    }

    // MARK: Planner Event Caller
    @MainActor
    static func plannerEventSortDate(
        at index: Int,
        /// May or may not contain the event being placed.
        in sortedEvents: [PlannerEvent],
        startOfDay: DateInRegion
    ) -> Date {
        generateSortDate(
            at: index,
            in: sortedEvents,
            startOfDay: startOfDay,
            getSortDate: {
                $0.sortDate
            },
            setSortDate: { event, sortDate in
                event.sortDate = sortDate
            }
        )
    }

    // MARK: Routine Event Item Caller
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
            getSortDate: {
                $0.sortDate
            },
            setSortDate: { item, sortDate in
                item.placement?.sortDate = sortDate
            }
        )
    }

    // MARK: - Generation Logic

    @MainActor
    private static func generateSortDate<Event>(
        at index: Int,
        /// May or may not contain the event being placed.
        in sortedEvents: [Event],
        startOfDay: DateInRegion,
        getSortDate: @MainActor (Event) -> Date,
        setSortDate: @MainActor (Event, Date) -> Void
    ) -> Date {
        generateSortDates(
            count: 1,
            at: index,
            in: sortedEvents,
            startOfDay: startOfDay,
            getSortDate: getSortDate,
            setSortDate: setSortDate
        )[0]
    }

    /// Evenly divides the gap at the index into `count + 1` intervals.
    /// Internal (not private) so unit tests can exercise the algorithm with lightweight fakes.
    /// Note: A single event in an empty day is placed at noon.
    @MainActor
    static func generateSortDates<Event>(
        count: Int,
        at index: Int,
        in sortedEvents: [Event],
        startOfDay: DateInRegion,
        getSortDate: @MainActor (Event) -> Date,
        setSortDate: @MainActor (Event, Date) -> Void
    ) -> [Date] {
        guard count > 0 else { return [] }

        // Note: An empty day (or an index past the end) inserts between the last event and the end of the day.
        let index = min(max(index, 0), sortedEvents.count)

        let dayStart = startOfDay.date
        let dayEnd = (startOfDay + 1.days).date

        func bounds() -> (prevDate: Date, nextDate: Date) {
            (
                index == 0 ? dayStart : getSortDate(sortedEvents[index - 1]),
                index >= sortedEvents.count
                    ? dayEnd : getSortDate(sortedEvents[index])
            )
        }

        var (prevDate, nextDate) = bounds()
        var interval = nextDate.timeIntervalSince(prevDate) / Double(count + 1)

        if interval < MINIMUM_SECONDS_GAP {
            // Interval too small. Normalize all events.
            normalizeSortDates(
                for: sortedEvents,
                startOfDay: startOfDay,
                setSortDate: setSortDate
            )

            (prevDate, nextDate) = bounds()
            interval = nextDate.timeIntervalSince(prevDate) / Double(count + 1)
        }

        return (1...count).map {
            prevDate.addingTimeInterval(interval * Double($0))
        }
    }

    // MARK: - Helpers

    @MainActor
    private static func normalizeSortDates<Event>(
        for events: [Event],
        startOfDay: DateInRegion,
        setSortDate: @MainActor (Event, Date) -> Void
    ) {
        let dayStart = startOfDay.date
        let dayEnd = (startOfDay + 1.days).date

        let increment =
            dayEnd.timeIntervalSince(dayStart) / Double(events.count + 1)

        for (i, event) in events.enumerated() {
            setSortDate(
                event,
                dayStart.addingTimeInterval(increment * Double(i + 1))
            )
        }
    }
}
