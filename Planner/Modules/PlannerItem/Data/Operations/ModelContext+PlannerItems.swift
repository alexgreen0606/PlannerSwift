//
//  ModelContext+PlannerItems.swift
//  Planner
//
//  Created by Alex Green on 11/24/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

extension ModelContext {
    // MARK: - CREATE

    @MainActor
    func createPlannerItem(
        at index: Int,
        in sortedItems: [PlannerItem],
        startOfDay: DateInRegion
    ) -> /// The ID of the new item.
        PlannerItemID
    {
        let sortDate = SortDateGenerator.plannerItemSortDate(
            at: index,
            in: sortedItems,
            startOfDay: startOfDay,
            modelContext: self
        )

        let newEvent = PlannerEvent(
            datestamp: startOfDay.datestamp,
            sortDates: [startOfDay.datestamp: sortDate]
        )

        insert(newEvent)
        safeSave("ModelContext+plannerItems createPlannerItem")

        return .plannerEvent(newEvent.stableId)
    }

    /// Gives every item in the planner that needs it a position (see `PlannerItem.placement`).
    ///
    /// Items new to the planner are placed together at the top, keeping their current (unplaced)
    /// order, which is chronological for calendar events. Routine occurrences are then placed near
    /// their routine siblings.
    @MainActor
    func placePlannerItems(
        /// All of the planner's list items, sorted by `PlannerItem.isOrderedBefore`.
        in sortedItems: [PlannerItem],
        startOfDay: DateInRegion,
        todaystamp: String
    ) {
        var placedItems: [PlannerItem] = []
        var topItems: [PlannerItem] = []
        var routineEventOccurrences: [RoutineEventOccurrence] = []

        for item in sortedItems {
            // Note: The item's state may be stale (ex: inserted by another loader of this planner
            // but not yet picked up by its query).
            let item = currentPlannerItem(item)

            switch item.placement(todaystamp: todaystamp) {
            case nil:
                placedItems.append(item)
            case .top:
                topItems.append(item)
            case .nearRoutineSiblings:
                if let occurrence = item.routineEventOccurrence {
                    routineEventOccurrences.append(occurrence)
                }
            }
        }

        guard !topItems.isEmpty || !routineEventOccurrences.isEmpty else {
            return
        }

        // MARK: Place new items at the top.

        if !topItems.isEmpty {
            let sortDates = SortDateGenerator.plannerItemSortDates(
                count: topItems.count,
                at: 0,
                in: placedItems,
                startOfDay: startOfDay,
                modelContext: self
            )

            for (item, sortDate) in zip(topItems, sortDates) {
                setSortDate(sortDate, for: item)
            }

            placedItems = topItems.map(currentPlannerItem) + placedItems
        }

        // MARK: Place routine occurrences near their siblings.

        placeRoutineEventOccurrences(
            routineEventOccurrences,
            in: placedItems,
            allItems: sortedItems,
            startOfDay: startOfDay
        )

        safeSave("ModelContext+PlannerItems placePlannerItems")
    }

    // MARK: - UPDATE

    @MainActor
    func movePlannerItem(
        /// The initial index within sortedPendingItems.
        initialIndex: Int,
        /// The target index within sortedItems.
        targetIndex: Int,
        sortedPendingItems: [PlannerItem],
        sortedItems: [PlannerItem],
        startOfDay: DateInRegion
    ) {
        let movedItem = sortedPendingItems[initialIndex]

        let sortDate = SortDateGenerator.plannerItemSortDate(
            at: targetIndex,
            in: sortedItems,
            startOfDay: startOfDay,
            modelContext: self
        )

        setSortDate(sortDate, for: movedItem)

        safeSave("ModelContext+plannerItems movePlannerItem")
    }

    /// Persists the edits made to an item by the list.
    @MainActor
    func handlePlannerItemChange(
        _ item: PlannerItem,
        in planner: Planner,
        startOfDay: DateInRegion,
        plannerLocation: Location?,
        ekEventStore: EKEventStore,
        showToast: (Toast) -> Void,
        todayService: TodayService,
        plannerCoverStore: PlannerCoverStore,
        settings: Settings
    ) {
        switch item.source {
        case .plannerEvent(let plannerEvent):
            let datestamps = handlePlannerEventChange(
                plannerEvent,
                in: planner,
                startOfDay: startOfDay,
                plannerLocation: plannerLocation,
                todayService: todayService,
                settings: settings
            )

            showCarriedOverToastIfMoved(
                datestamps: datestamps,
                sourceDatestamp: planner.datestamp,
                todaystamp: todayService.todaystamp,
                showToast: showToast,
                plannerCoverStore: plannerCoverStore
            )

        case .ekEvent(let ekEvent, _):
            // The list has already written the draft to the EKEvent. Save it to the calendar.
            guard ekEvent.hasChanges,
                ekEventStore.attemptUpdateEvent(ekEvent)
            else { return }

        case .routineEvent(let occurrence):
            let datestamps = handleRoutineEventOccurrenceChange(
                occurrence,
                in: planner,
                startOfDay: startOfDay,
                plannerLocation: plannerLocation,
                todayService: todayService,
                settings: settings
            )

            showCarriedOverToastIfMoved(
                datestamps: datestamps,
                sourceDatestamp: planner.datestamp,
                todaystamp: todayService.todaystamp,
                showToast: showToast,
                plannerCoverStore: plannerCoverStore
            )
        }
    }

    @MainActor
    func shiftPlannerItems(
        _ items: [PlannerItem],
        days: DateComponents,
        sourceDatestamp: String,
        destinationDatestamp: String,
        todayService: TodayService,
        ekEventStore: EKEventStore,
        settings: Settings
    ) -> /// The number of items that were shifted.
        Int
    {
        var movedModels: [PlannerPositioned] = []

        for item in items.sorted(by: PlannerItem.isOrderedBefore) {
            if let movedModel = shiftPlannerItem(
                item,
                days: days,
                sourceDatestamp: sourceDatestamp,
                destinationDatestamp: destinationDatestamp,
                todayStartOfDay: todayService.todayStartOfDay,
                ekEventStore: ekEventStore,
                settings: settings
            ) {
                movedModels.append(movedModel)
            }
        }

        // Place the items together at the top of their new planner, keeping their order.
        // Note: Any other planner the items landed in places them when it loads.
        placeAtTop(
            movedModels,
            on: getPlanner(for: destinationDatestamp).startOfDay(
                settings: settings
            ),
            ekEventStore: ekEventStore
        )

        safeSave("ModelContext+plannerItems shiftPlannerItems")
        return movedModels.count
    }

    @MainActor
    func shiftPlannerItem(
        _ item: PlannerItem,
        days: DateComponents,
        sourceDatestamp: String,
        destinationDatestamp: String,
        todayStartOfDay: DateInRegion,
        ekEventStore: EKEventStore,
        settings: Settings
    )
        -> /// The model holding the item's positions. Nil when the item didn't leave its planner.
        PlannerPositioned?
    {
        switch item.source {
        case .plannerEvent(let plannerEvent):
            if let time = plannerEvent.time {
                plannerEvent.time = time + days
            }

            plannerEvent.datestamp = destinationDatestamp

            let datestamps = ensureValidPlannerEventPosition(
                for: plannerEvent,
                todayStartOfDay: todayStartOfDay,
                settings: settings
            )

            // If the source planner still holds the event, it was force-pushed back
            // due to a flag (the planner is today's planner).
            return datestamps.contains(sourceDatestamp) ? nil : plannerEvent

        case .ekEvent(let ekEvent, let state):
            guard ekEvent.calendar.allowsContentModifications else {
                return nil
            }

            // Shift the start and end dates and save.
            ekEvent.startDate = ekEvent.startDate + days
            ekEvent.endDate = ekEvent.endDate + days

            guard ekEventStore.attemptUpdateEvent(ekEvent) else {
                return nil
            }

            // Note: Keeps the event's Planner data (ex: completion).
            let state = ensureEkEventPlannerState(for: ekEvent, existing: state)

            relinkEkEventPlannerState(state, to: ekEvent, settings: settings)

            return state

        case .routineEvent(let occurrence):
            let didMove = shiftRoutineEventOccurrence(
                occurrence,
                days: days,
                sourceDatestamp: sourceDatestamp,
                destinationDatestamp: destinationDatestamp,
                todayStartOfDay: todayStartOfDay,
                settings: settings
            )

            return didMove ? occurrence.ensureState() : nil
        }
    }

    /// Places items that moved into a planner together at its top, in the given order.
    @MainActor
    func placeAtTop(
        _ models: [PlannerPositioned],
        on startOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) {
        guard !models.isEmpty else { return }

        let datestamp = startOfDay.datestamp
        let movedModelIds = Set(models.map { ObjectIdentifier($0) })

        let sortedPlacedModels = getPositionedModels(
            on: startOfDay,
            ekEventStore: ekEventStore
        )
        .filter {
            !movedModelIds.contains(ObjectIdentifier($0))
                && $0.sortDate(in: datestamp) != nil
        }
        .sorted {
            $0.sortDate(in: datestamp)! < $1.sortDate(in: datestamp)!
        }

        let sortDates = SortDateGenerator.generateSortDates(
            count: models.count,
            at: 0,
            in: sortedPlacedModels,
            startOfDay: startOfDay,
            getSortDate: { $0.sortDate(in: datestamp)! },
            setSortDate: { $0.setSortDate($1, in: datestamp) }
        )

        for (model, sortDate) in zip(models, sortDates) {
            model.setSortDate(sortDate, in: datestamp)
        }
    }

    @MainActor
    func setSortDate(_ sortDate: Date, for item: PlannerItem) {
        guard let datestamp = item.startOfDay?.datestamp else {
            assertionFailure(
                "ModelContext+PlannerItems setSortDate: The item isn't listed in a planner."
            )
            return
        }

        switch item.source {
        case .plannerEvent(let plannerEvent):
            plannerEvent.setSortDate(sortDate, in: datestamp)

        case .ekEvent(let ekEvent, let state):
            ensureEkEventPlannerState(for: ekEvent, existing: state)
                .setSortDate(sortDate, in: datestamp)

        case .routineEvent(let occurrence):
            occurrence.ensureState().setSortDate(sortDate, in: datestamp)
        }
    }

    // MARK: - DELETE

    @MainActor
    func deletePlannerItem(
        _ item: PlannerItem,
        /// Deletes calendar events if defined, otherwise they are preserved.
        ekEventStore: EKEventStore? = nil,
        skipSave: Bool = false
    ) {
        switch item.source {
        case .plannerEvent(let plannerEvent):
            delete(plannerEvent)

        case .ekEvent(let ekEvent, let state):
            guard let ekEventStore else { return }

            if !ekEventStore.attemptDeleteEvent(ekEvent) {
                return
            }

            deleteEkEventPlannerState(for: ekEvent, existing: state)

        case .routineEvent(let occurrence):
            // The occurrence is only removed from its planner. The routine is unaffected.
            removeRoutineEventOccurrence(occurrence)
        }

        guard !skipSave else { return }

        safeSave("ModelContext+plannerItems deletePlannerItem")
    }

    @MainActor
    func deletePlannerItems(
        _ items: [PlannerItem],
        /// Deletes calendar events if defined, otherwise they are preserved.
        ekEventStore: EKEventStore? = nil
    ) {
        for item in items {
            deletePlannerItem(
                item,
                ekEventStore: ekEventStore,
                skipSave: true
            )
        }

        safeSave("ModelContext+plannerItems deletePlannerItems")
    }

    // MARK: - Helpers

    /// Returns the item with its current planner state. The state captured by a loader may be
    /// stale (ex: created by another loader of the same planner).
    @MainActor
    private func currentPlannerItem(_ item: PlannerItem) -> PlannerItem {
        switch item.source {
        case .plannerEvent:
            return item

        case .ekEvent(let ekEvent, let state):
            return PlannerItem(
                ekEvent: ekEvent,
                state: state ?? getEkEventPlannerState(for: ekEvent),
                startOfDay: item.startOfDay
            ) ?? item

        case .routineEvent(let occurrence):
            return PlannerItem(
                routineEventOccurrence: RoutineEventOccurrence(
                    series: occurrence.series,
                    originDatestamp: occurrence.originDatestamp,
                    originStartOfDay: occurrence.originStartOfDay,
                    state: occurrence.currentState
                ),
                startOfDay: item.startOfDay
            )
        }
    }

    /// The planner's planner events, calendar event states, and routine occurrence states.
    private func getPositionedModels(
        on startOfDay: DateInRegion,
        ekEventStore: EKEventStore
    ) -> [PlannerPositioned] {
        do {
            let plannerEvents = try fetch(
                FetchDescriptor<PlannerEvent>(
                    predicate: PlannerEvent.listEvents(on: startOfDay)
                )
            )

            let routineEventStates = try fetch(
                FetchDescriptor<RoutineEventPlannerState>(
                    predicate: RoutineEventPlannerState.plannerStates(
                        on: startOfDay
                    )
                )
            )

            let ekEventStates = getListEkEventPlannerStates(
                on: startOfDay,
                ekEventStore: ekEventStore
            )

            return plannerEvents + ekEventStates + routineEventStates
        } catch {
            assertionFailure(
                "ERROR ModelContext+PlannerItems getPositionedModels: \(error)"
            )
        }

        return []
    }
}
