//
//  ModelContext+RoutineEventPlannerState.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import Foundation
import SwiftData
import SwiftDate

extension ModelContext {
    // MARK: - CREATE

    /// Places every routine event occurrence in the planner that needs it: occurrences without a
    /// `RoutineEventPlannerState` yet (which creates one), and occurrences whose series moved within
    /// its routine since they were placed.
    ///
    /// Occurrences are placed near their routine siblings in the planner. When no siblings have
    /// been placed, they're placed at the bottom of the planner, in routine order.
    @MainActor
    func placeRoutineEventItems(
        /// All of the planner's list items, sorted by sortDate.
        in sortedItems: [PlannerItem],
        startOfDay: DateInRegion,
        todaystamp: String
    ) {
        let datestamp = startOfDay.datestamp

        guard let weekday = Weekday.forDatestamp(datestamp) else { return }

        var placedItems: [PlannerItem] = []
        var unplacedOccurrences: [RoutineEventOccurrence] = []

        for item in sortedItems {
            guard let itemOccurrence = item.routineEventOccurrence else {
                placedItems.append(item)
                continue
            }

            // Note: The item's state may be stale (e.g. inserted by another loader of this planner
            // but not yet picked up by its query).
            let occurrence = RoutineEventOccurrence(
                series: itemOccurrence.series,
                originDatestamp: itemOccurrence.originDatestamp,
                originStartOfDay: itemOccurrence.originStartOfDay,
                state: itemOccurrence.state
                    ?? itemOccurrence.series.plannerState(
                        on: itemOccurrence.originDatestamp
                    )
            )

            guard occurrence.needsRoutinePlacement(todaystamp: todaystamp)
            else {
                placedItems.append(item)
                continue
            }

            unplacedOccurrences.append(occurrence)
        }

        guard !unplacedOccurrences.isEmpty else { return }

        // The planner's generated occurrences, in the weekday's routine order.
        let routineSortedSeriesIds =
            sortedItems
            .compactMap(\.routineEventOccurrence)
            .filter { $0.originDatestamp == datestamp }
            .map(\.series)
            .sorted {
                ($0.placement(for: weekday)?.sortDate ?? .distantFuture)
                    < ($1.placement(for: weekday)?.sortDate ?? .distantFuture)
            }
            .map(\.stableId)

        let routineSortedUnplacedOccurrences = unplacedOccurrences.sorted {
            (routineSortedSeriesIds.firstIndex(of: $0.series.stableId) ?? 0)
                < (routineSortedSeriesIds.firstIndex(of: $1.series.stableId)
                    ?? 0)
        }

        for occurrence in routineSortedUnplacedOccurrences {
            let targetIndex = generateRoutineEventOccurrenceIndex(
                near: occurrence.series.stableId,
                routineSortedSeriesIds: routineSortedSeriesIds,
                originDatestamp: occurrence.originDatestamp,
                in: placedItems
            )

            let sortDate = SortDateGenerator.plannerItemSortDate(
                at: targetIndex,
                in: placedItems,
                startOfDay: startOfDay,
                modelContext: self
            )

            let state = occurrence.ensureState(sortDate: sortDate)
            state.sortDate = sortDate
            state.placementMoveId = occurrence.routinePlacement?.moveId

            // Track the occurrence at its position so later occurrences can be placed near it.
            placedItems.insert(
                PlannerItem(
                    routineEventOccurrence: RoutineEventOccurrence(
                        series: occurrence.series,
                        originDatestamp: occurrence.originDatestamp,
                        originStartOfDay: occurrence.originStartOfDay,
                        state: state
                    )
                ),
                at: targetIndex
            )
        }

        safeSave("ModelContext+RoutineEventPlannerState placeRoutineEventItems")
    }

    // MARK: - UPDATE

    /// Saves the event form to a routine event occurrence.
    /// The occurrence is only customized when its content changes.
    @MainActor
    func updateRoutineEventOccurrence(
        _ occurrence: RoutineEventOccurrence,
        with draftPlannerEvent: DraftPlannerEvent,
        destinationDatestamp: String,
        sourcePlanner: Planner?,
        todayService: TodayService,
        settings: Settings
    ) -> /// The datestamps the occurrence is now in.
        Set<String>
    {
        let title = draftPlannerEvent.title.trimmed
        let notes = draftPlannerEvent.notes.trimmed
        let time = draftPlannerEvent.hasTime ? draftPlannerEvent.date : nil
        let datestamp = time == nil ? destinationDatestamp : nil

        let contentChanged =
            title != occurrence.title
            || notes != occurrence.notes
            || time != occurrence.time
            || datestamp != occurrence.datestamp
            || draftPlannerEvent.location !== occurrence.location

        let state: RoutineEventPlannerState

        if contentChanged {
            state = occurrence.ensureCustomizedState()

            state.title = title
            state.notes = notes
            state.time = time
            state.datestamp = datestamp
            state.location = draftPlannerEvent.location
        } else {
            state = occurrence.ensureState()
        }

        state.isFlagged = draftPlannerEvent.isFlagged

        // The edits may have returned the occurrence to its routine's content.
        occurrence.revertToRoutineIfUnchanged()

        // Note: Saving the context here will delete the location.
        // Allow the context to auto-save when ready.

        return ensureValidRoutineEventPlannerStatePosition(
            for: occurrence,
            sourceDatestamp: sourcePlanner?.datestamp,
            todayStartOfDay: todayService.todayStartOfDay,
            settings: settings
        )
    }

    /// Persists an inline edit. Moves a time typed into the title (ex: "Gym 6 PM") onto the occurrence.
    @MainActor
    func handleRoutineEventOccurrenceChange(
        _ occurrence: RoutineEventOccurrence,
        in planner: Planner,
        startOfDay: DateInRegion,
        plannerLocation: Location?,
        todayService: TodayService,
        settings: Settings
    ) -> /// The datestamps the occurrence is now in.
        Set<String>
    {
        if let plannerLocation,
            let (time, updatedTitle) = occurrence.title.extractTime(
                for: startOfDay
            ),
            !updatedTitle.isEmpty
        {
            // MARK: Title has a time value. Re-configure the occurrence.

            let state = occurrence.ensureCustomizedState()

            state.title = updatedTitle
            state.time = time
            state.datestamp = nil
            state.location = plannerLocation
        }

        // The edits may have returned the occurrence to its routine's content.
        occurrence.revertToRoutineIfUnchanged()

        // MARK: Place the occurrence in its planner if it moved due to flagging.

        let datestamps = ensureValidRoutineEventPlannerStatePosition(
            for: occurrence,
            sourceDatestamp: planner.datestamp,
            todayStartOfDay: todayService.todayStartOfDay,
            settings: settings
        )

        safeSave(
            "ModelContext+RoutineEventPlannerState handleRoutineEventOccurrenceChange"
        )

        return datestamps
    }

    /// Moves a routine event occurrence by a number of days. The occurrence is customized.
    @MainActor
    func shiftRoutineEventOccurrence(
        _ occurrence: RoutineEventOccurrence,
        days: DateComponents,
        sourceDatestamp: String,
        destinationDatestamp: String,
        todayStartOfDay: DateInRegion,
        settings: Settings
    ) -> /// True when the occurrence left its source planner.
        Bool
    {
        let state = occurrence.ensureCustomizedState()

        if let time = state.time {
            state.time = time + days
            state.datestamp = nil
        } else {
            state.datestamp = destinationDatestamp
        }

        let datestamps = ensureValidRoutineEventPlannerStatePosition(
            for: occurrence,
            sourceDatestamp: sourceDatestamp,
            todayStartOfDay: todayStartOfDay,
            settings: settings
        )

        // If the source planner still holds the occurrence, it was force-pushed back
        // due to a flag (the planner is today's planner).
        return !datestamps.contains(sourceDatestamp)
    }

    // TODO: should we just make the sort date nil instead of running this synchronously
    
    /// Ensures that moved occurrences end up at the top of their new planner day, and that flagged,
    /// incomplete, past occurrences are carried into today (matches `ensureValidPlannerEventPosition`).
    @MainActor
    func ensureValidRoutineEventPlannerStatePosition(
        for occurrence: RoutineEventOccurrence,
        sourceDatestamp: String? = nil,
        todayStartOfDay: DateInRegion? = nil,
        settings: Settings
    ) -> /// The datestamps the occurrence is now in.
        Set<String>
    {
        let state = occurrence.ensureState()

        // Carry flagged, incomplete, past occurrences into today.
        if let todayStartOfDay,
            state.isFlagged,
            !state.isCompleted,
            state.isPast(todayStartOfDay: todayStartOfDay)
        {
            occurrence.ensureCustomizedState()

            state.time = nil
            state.datestamp = todayStartOfDay.datestamp
        }

        guard state.isCustomized else {
            // Uncustomized occurrences never leave the planner they were generated in.
            return [state.originDatestamp]
        }

        let sortedStartsOfDays = getSortedPlannerStartOfDays(
            for: state.time,
            datestamp: state.datestamp ?? state.originDatestamp,
            settings: settings
        )

        guard let earliestStartOfDay = sortedStartsOfDays.first else {
            return []
        }

        let startsOfDaysSet = Set(sortedStartsOfDays.map(\.datestamp))

        if let sourceDatestamp,
            startsOfDaysSet.contains(sourceDatestamp)
        {
            // The occurrence has not moved planners. Reuse its existing sort date.
            return startsOfDaysSet
        }

        // Place the occurrence at the top of its earliest planner.
        state.sortDate = SortDateGenerator.plannerEventSortDate(
            at: 0,
            in: getSortedListEvents(on: earliestStartOfDay),
            startOfDay: earliestStartOfDay
        )

        return startsOfDaysSet
    }

    /// Carries flagged, incomplete routine event occurrences from past planners into today.
    /// The occurrences are placed at the top of today's planner, below the given bound.
    ///
    /// Note: Does not save the context.
    @MainActor
    func carryOverPastFlaggedRoutineEventPlannerStates(
        todayStartOfDay: DateInRegion,
        /// The sort date of the item at the top of today's planner. Nil when today's planner is empty.
        topSortDate: Date?
    ) {
        let todaystamp = todayStartOfDay.datestamp

        let states: [RoutineEventPlannerState]

        do {
            states = try fetch(
                FetchDescriptor<RoutineEventPlannerState>(
                    predicate: RoutineEventPlannerState.carryOverStates(
                        todaystamp: todaystamp
                    ),
                    sortBy: [SortDescriptor(\.sortDate)]
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+RoutineEventPlannerState carryOverPastFlaggedRoutineEventPlannerStates: \(error)"
            )
            return
        }

        var carriedStates: [RoutineEventPlannerState] = []

        for state in states {
            guard let series = state.series,
                state.isPast(todayStartOfDay: todayStartOfDay)
            else { continue }

            RoutineEventOccurrence(
                series: series,
                originDatestamp: state.originDatestamp,
                originStartOfDay: state.originDatestamp.startOfDay(
                    in: todayStartOfDay.region
                ),
                state: state
            ).ensureCustomizedState()

            state.time = nil
            state.datestamp = todaystamp
            carriedStates.append(state)
        }

        // Place the occurrences together above the bound, keeping their original order.
        let sortDates = SortDateGenerator.evenlySpacedDates(
            count: carriedStates.count,
            after: todayStartOfDay.date,
            before: topSortDate ?? (todayStartOfDay + 1.days).date
        )

        for (state, sortDate) in zip(carriedStates, sortDates) {
            state.sortDate = sortDate
        }
    }

    // MARK: - DELETE

    /// Removes a routine event occurrence from its planner. The routine is unaffected.
    @MainActor
    func removeRoutineEventOccurrence(_ occurrence: RoutineEventOccurrence) {
        occurrence.ensureState().isRemoved = true
    }
}

// MARK: - Helpers

/// Finds a position for a routine event occurrence in its planner that places it as close as possible
/// to its routine siblings. Defaults to the bottom of the planner.
@MainActor
private func generateRoutineEventOccurrenceIndex(
    near seriesId: UUID,
    /// The series IDs of the planner's generated occurrences, sorted by their weekday routine position.
    routineSortedSeriesIds: [UUID],
    /// The day the occurrence was generated on.
    originDatestamp: String,
    /// The planner's placed items. Should not contain the occurrence.
    in sortedItems: [PlannerItem]
) -> Int {
    func plannerIndex(of siblingSeriesId: UUID) -> Int? {
        sortedItems.firstIndex {
            guard let occurrence = $0.routineEventOccurrence else {
                return false
            }

            return occurrence.series.stableId == siblingSeriesId
                && occurrence.originDatestamp == originDatestamp
        }
    }

    guard
        let routineIndex = routineSortedSeriesIds.firstIndex(of: seriesId)
    else {
        return sortedItems.count
    }

    // Expand outward to find a sibling that has been placed in the planner.
    for distance in 1..<max(routineSortedSeriesIds.count, 1) {
        // Place below the upper sibling.
        let upperIndex = routineIndex - distance
        if upperIndex >= 0,
            let index = plannerIndex(of: routineSortedSeriesIds[upperIndex])
        {
            return index + 1
        }

        // Place above the lower sibling.
        let lowerIndex = routineIndex + distance
        if lowerIndex < routineSortedSeriesIds.count,
            let index = plannerIndex(of: routineSortedSeriesIds[lowerIndex])
        {
            return index
        }
    }

    return sortedItems.count
}
