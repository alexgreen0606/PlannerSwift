//
//  PlannerItemContextLoader.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

struct PlannerItemContextLoaderView<Content: View>: View {
    private let planner: Planner
    private let settings: Settings
    private let content: (PlannerItemContext) -> Content

    init(
        planner: Planner,
        calendarService: CalendarService,
        settings: Settings,
        @ViewBuilder content: @escaping (PlannerItemContext) -> Content
    ) {
        self.planner = planner
        self.settings = settings
        self.content = content

        let startOfDay = planner.startOfDay(settings: settings)

        _ekEventLoader = StateObject(
            wrappedValue: PlannerEkEventLoader(
                calendarService: calendarService,
                startOfDay: startOfDay
            )
        )

        // Note: Positions are per planner, so the events are sorted in memory (see `mergeItems`).
        _plannerEvents = Query(
            filter: PlannerEvent.listEvents(on: startOfDay)
        )
    }

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService

    @Query private var plannerEvents: [PlannerEvent]

    @StateObject private var ekEventLoader: PlannerEkEventLoader

    private var startOfDay: DateInRegion {
        planner.startOfDay(settings: settings)
    }

    // Refreshes the calendar events when the planner's 24-hour window moves, and/or when the visible calendars change.
    private var ekEventReloadKey: String {
        PlannerEkEventLoader.reloadKey(
            startOfDay: startOfDay,
            calendarService: calendarService
        )
    }

    /// Chips carry no Planner-only data, so they never need an `EkEventPlannerState`.
    private var chipItems: [PlannerItem] {
        ekEventLoader.sortedChipEvents.compactMap {
            PlannerItem(
                ekEvent: $0,
                state: nil,
                startOfDay: startOfDay
            )
        }
    }

    // MARK: - Body

    var body: some View {
        EkEventPlannerStateLoaderView(
            ekEvents: ekEventLoader.sortedListEvents,
            startOfDay: startOfDay
        ) { ekEventItems in
            PlannerRoutineEventLoaderView(
                planner: planner,
                startOfDay: startOfDay
            ) { routineEventItems in
                let sortedListItems = mergeItems(
                    ekEventItems + routineEventItems
                )

                content(
                    PlannerItemContext(
                        sortedListItems: sortedListItems,
                        sortedChipItems: chipItems,
                        sortedBirthdayItems: ekEventLoader.sortedBirthdayItems
                    )
                )
                .onChange(
                    of: unplacedItemIds(sortedListItems),
                    initial: true
                ) { _, unplacedIds in
                    guard !unplacedIds.isEmpty else { return }

                    modelContext.placePlannerItems(
                        in: sortedListItems,
                        startOfDay: startOfDay,
                        todaystamp: todayService.todaystamp
                    )
                }
            }
        }
        .onChange(of: ekEventReloadKey) { _, _ in
            ekEventLoader.update(startOfDay: startOfDay)
        }
    }

    // MARK: - Functions

    /// Items that need a position in the planner (see `PlannerItem.placement`).
    private func unplacedItemIds(_ sortedListItems: [PlannerItem])
        -> [PlannerItemID]
    {
        sortedListItems
            .filter {
                $0.placement(todaystamp: todayService.todaystamp) != nil
            }
            .map(\.id)
    }

    private func mergeItems(_ unownedItems: [PlannerItem])
        -> [PlannerItem]
    {
        (plannerEvents.map {
            PlannerItem(plannerEvent: $0, startOfDay: startOfDay)
        }
            + unownedItems)
            .sorted(by: PlannerItem.isOrderedBefore)
    }
}
