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
    // MARK: CREATE

    /// Places routine event occurrences near their routine siblings in the planner. When no
    /// siblings have been placed, they're placed at the bottom of the planner, in routine order.
    ///
    /// Note: Called by `placePlannerItems`. Does not save the context.
    @MainActor
    func placeRoutineEventOccurrences(
        _ unplacedOccurrences: [RoutineEventOccurrence],
        /// The planner's placed items, sorted. Should not contain the occurrences.
        in sortedPlacedItems: [PlannerItem],
        /// All of the planner's list items.
        allItems: [PlannerItem],
        startOfDay: DateInRegion
    ) {
        let datestamp = startOfDay.datestamp

        guard !unplacedOccurrences.isEmpty,
            let weekday = Weekday.forDatestamp(datestamp)
        else { return }

        var placedItems = sortedPlacedItems

        // The planner's generated occurrences, in the weekday's routine order.
        let routineSortedSeriesIds =
            allItems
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
            // Place near its routine siblings. Defaults to the bottom of the planner.
            let targetIndex =
                generateNeighborIndex(
                    near: occurrence.series.stableId,
                    in: routineSortedSeriesIds
                ) { siblingSeriesId in
                    placedItems.firstIndex {
                        guard let sibling = $0.routineEventOccurrence else {
                            return false
                        }

                        return sibling.series.stableId == siblingSeriesId
                            && sibling.originDatestamp
                                == occurrence.originDatestamp
                    }
                } ?? placedItems.count

            let sortDate = SortDateGenerator.plannerItemSortDate(
                at: targetIndex,
                in: placedItems,
                startOfDay: startOfDay,
                modelContext: self
            )

            let state = occurrence.ensureState()
            state.setSortDate(sortDate, in: datestamp)
            state.placementMoveId = occurrence.routinePlacement?.moveId

            // Track the occurrence at its position so later occurrences can be placed near it.
            placedItems.insert(
                PlannerItem(
                    routineEventOccurrence: RoutineEventOccurrence(
                        series: occurrence.series,
                        originDatestamp: occurrence.originDatestamp,
                        originStartOfDay: occurrence.originStartOfDay,
                        state: state
                    ),
                    startOfDay: startOfDay
                ),
                at: targetIndex
            )
        }
    }

    // MARK: UPDATE

    /// Saves the event form to a routine event occurrence.
    /// The occurrence is only customized when its content changes.
    @MainActor
    func updateRoutineEventOccurrence(
        _ occurrence: RoutineEventOccurrence,
        with draftPlannerEvent: DraftPlannerEvent,
        destinationDatestamp: String,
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
            todayStartOfDay: todayStartOfDay,
            settings: settings
        )

        // If the source planner still holds the occurrence, it was force-pushed back
        // due to a flag (the planner is today's planner).
        return !datestamps.contains(sourceDatestamp)
    }

    /// Drops the occurrence's positions in planners it left, so planners it moved into place it at
    /// their top when they load. Also carries flagged, incomplete, past occurrences into today
    /// (matches `ensureValidPlannerEventPosition`).
    @MainActor
    func ensureValidRoutineEventPlannerStatePosition(
        for occurrence: RoutineEventOccurrence,
        todayStartOfDay: DateInRegion,
        settings: Settings
    ) -> /// The datestamps the occurrence is now in.
        Set<String>
    {
        let state = occurrence.ensureState()

        // Carry flagged, incomplete, past occurrences into today.
        if state.isFlagged,
            !state.isCompleted,
            state.isPast(todayStartOfDay: todayStartOfDay)
        {
            occurrence.ensureCustomizedState()

            state.time = nil
            state.datestamp = todayStartOfDay.datestamp
        }

        let datestamps: Set<String> = {
            guard state.isCustomized else {
                // Uncustomized occurrences never leave the planner they were generated in.
                return [state.originDatestamp]
            }

            return Set(
                getSortedPlannerStartOfDays(
                    for: state.time,
                    datestamp: state.datestamp ?? state.originDatestamp,
                    settings: settings
                ).map(\.datestamp)
            )
        }()

        state.keepSortDates(in: datestamps)

        return datestamps
    }

    /// Moves flagged, incomplete routine event occurrences from past planners into today.
    /// Their old positions are kept, so the caller can order and place them in today's planner.
    ///
    /// Note: Does not save the context.
    @MainActor
    func carryOverFlaggedRoutineEventPlannerStates(
        todayStartOfDay: DateInRegion
    ) -> /// The states moved into today.
        [RoutineEventPlannerState]
    {
        let todaystamp = todayStartOfDay.datestamp

        let states: [RoutineEventPlannerState]

        do {
            states = try fetch(
                FetchDescriptor<RoutineEventPlannerState>(
                    predicate: RoutineEventPlannerState.carryOverStates(
                        todaystamp: todaystamp
                    )
                )
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+RoutineEventPlannerState carryOverPastFlaggedRoutineEventPlannerStates: \(error)"
            )
            return []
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

        return carriedStates
    }

    // MARK: DELETE

    /// Removes a routine event occurrence from its planner. The routine is unaffected.
    @MainActor
    func removeRoutineEventOccurrence(_ occurrence: RoutineEventOccurrence) {
        occurrence.ensureState().isRemoved = true
    }
}
