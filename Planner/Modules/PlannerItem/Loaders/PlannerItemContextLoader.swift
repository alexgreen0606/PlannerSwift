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
        /// Fetches calendar events on the main thread, so the content shows on the first frame
        /// instead of fading in. For the one planner opened, not those built while swiping.
        loadsImmediately: Bool = false,
        @ViewBuilder content: @escaping (PlannerItemContext) -> Content
    ) {
        self.planner = planner
        self.settings = settings
        self.content = content

        let startOfDay = planner.startOfDay(settings: settings)

        _ekEventLoader = StateObject(
            wrappedValue: PlannerEkEventLoader(
                calendarService: calendarService,
                startOfDay: startOfDay,
                // Note: Planners are built while swiping between days, so their fetch can't block.
                loadsInBackground: !loadsImmediately
            )
        )

        // Note: Positions are per planner, so the events are sorted in memory (see `mergeItems`).
        _plannerEvents = Query(
            filter: PlannerEvent.listEvents(on: startOfDay)
        )
    }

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
        ZStack {
            // Note: Waits for the calendar events, so the list appears once instead of the calendar
            // events popping in after the rest.
            if ekEventLoader.hasLoaded {
                contents
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: ekEventLoader.hasLoaded)
        .onChange(of: ekEventReloadKey) { _, _ in
            ekEventLoader.update(startOfDay: startOfDay)
        }
    }

    private var contents: some View {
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
            }
        }
    }

    // MARK: - Functions

    /// The planner's items in list order.
    ///
    /// Note: Read-only. Items without a position are shown where they'll be placed, and are only
    /// placed by an edit that needs their positions (see `ModelContext.placePlannerItems`).
    private func mergeItems(_ unownedItems: [PlannerItem])
        -> [PlannerItem]
    {
        PlannerItem.plannerOrder(
            plannerEvents.map {
                PlannerItem(plannerEvent: $0, startOfDay: startOfDay)
            } + unownedItems,
            startOfDay: startOfDay,
            todaystamp: todayService.todaystamp
        )
    }
}
