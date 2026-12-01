//
//  ModelContext+RoutineEventSeries.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation
import SwiftData
import SwiftDate

extension ModelContext {
    // MARK: - CREATE

    @MainActor
    func createRoutineEventSeries(
        at index: Int,
        in sortedItems: [RoutineEventItem],
        weekday: Weekday,
        todaystamp: String
    ) -> /// The ID of the new series.
        UUID
    {
        let sortDate = generateRoutineEventItemSortDate(
            at: index,
            in: sortedItems
        )

        let series = RoutineEventSeries()

        _ = RoutineEventVersion(
            series: series,
            title: "",
            notes: "",
            time: nil,
            weekdays: [weekday],
            startDatestamp: todaystamp
        )

        _ = RoutineEventPlacement(
            series: series,
            weekday: weekday,
            sortDate: sortDate
        )

        insert(series)

        // Note: Don't save the context here.
        // It can cause flickered duplicates in the list.

        return series.stableId
    }

    // MARK: - READ

    /// The weekday's routine as of today, sorted by position.
    @MainActor
    func getSortedRoutineEventItems(
        for weekday: Weekday,
        todaystamp: String
    ) -> [RoutineEventItem] {
        do {
            let sortedPlacements = try fetch(
                FetchDescriptor<RoutineEventPlacement>(
                    predicate: RoutineEventPlacement.placements(for: weekday),
                    sortBy: [SortDescriptor(\.sortDate)]
                )
            )

            return sortedPlacements.routineEventItems(
                for: weekday,
                todaystamp: todaystamp
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+RoutineEventSeries getSortedRoutineEventItems: \(error)"
            )
        }

        return []
    }

    // MARK: - UPDATE

    @MainActor
    func moveRoutineEventItem(
        from initialIndex: Int,
        to targetIndex: Int,
        sortedItems: [RoutineEventItem]
    ) {
        let movedItem = sortedItems[initialIndex]

        movedItem.placement?.move(
            to: generateRoutineEventItemSortDate(
                at: targetIndex,
                in: sortedItems
            )
        )

        safeSave("ModelContext+RoutineEventSeries moveRoutineEventItem")
    }

    /// Persists an inline title edit. Moves a time typed into the title (ex: "Gym 6 PM")
    /// onto the series.
    @MainActor
    func handleRoutineEventItemChange(_ item: RoutineEventItem) {
        if let version = item.version,
            version.time == nil,
            let (time, updatedTitle) = version.title.extractTime(
                for: RoutineData.BASE_START_OF_DAY
            ),
            !updatedTitle.isEmpty,
            let editableVersion = item.series.editableVersion(
                on: item.todaystamp
            )
        {
            editableVersion.title = updatedTitle
            editableVersion.time = time
        }

        safeSave("ModelContext+RoutineEventSeries handleRoutineEventItemChange")
    }
}

// MARK: - Helpers

extension Array where Element == RoutineEventPlacement {
    /// Converts sorted placements into the weekday's visible routine items.
    /// Skips series that don't appear on the weekday today, and duplicated placements.
    @MainActor
    func routineEventItems(
        for weekday: Weekday,
        todaystamp: String
    ) -> [RoutineEventItem] {
        var seenIds: Set<UUID> = []

        return compactMap { placement in
            guard let series = placement.series,
                seenIds.insert(series.stableId).inserted
            else {
                return nil
            }

            return RoutineEventItem(
                series: series,
                weekday: weekday,
                todaystamp: todaystamp
            )
        }
    }
}
