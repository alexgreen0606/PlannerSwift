//
//  PlannerPreviewLoader.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

/// Loads everything a planner preview needs and structures it into a `PlannerPreviewContext`.
/// Used by both the planner list and the trip day previews.
///
/// Unlike `PlannerContextLoaderView`, this loader is read-only: it never creates
/// `EkEventPlannerState`s for new calendar events or `RoutineEventPlannerState`s for routine
/// occurrences. Placement happens when the planner is opened.
struct PlannerPreviewLoaderView<Content: View>: View {
    private let datestamp: String
    private let activeQuery: PlannerSearchQuery?
    private let includeTrip: Bool
    private let maxPreviewSlots: Int
    private let settings: Settings
    private let content: (Planner, PlannerPreviewContext) -> Content

    init(
        datestamp: String,
        activeQuery: PlannerSearchQuery? = nil,
        /// False when the preview is already shown within its trip.
        includeTrip: Bool = true,
        maxPreviewSlots: Int = PlannerPreviewContext.DEFAULT_MAX_PREVIEW_SLOTS,
        settings: Settings,
        @ViewBuilder content: @escaping (Planner, PlannerPreviewContext) ->
            Content
    ) {
        self.datestamp = datestamp
        self.activeQuery = activeQuery
        self.includeTrip = includeTrip
        self.maxPreviewSlots = maxPreviewSlots
        self.settings = settings
        self.content = content
    }

    @EnvironmentObject private var calendarService: CalendarService

    // MARK: Body

    var body: some View {
        // Note: Days without a stored planner still preview, using the home location.
        PlannerLoaderView(
            datestamp: datestamp,
            usesPlaceholder: true
        ) { planner in
            PlannerPreviewItemLoaderView(
                planner: planner,
                calendarService: calendarService,
                settings: settings
            ) { items in
                content(
                    planner,
                    PlannerPreviewContext(
                        planner: planner,
                        activeQuery: activeQuery,
                        items: items,
                        includeTrip: includeTrip,
                        maxPreviewSlots: maxPreviewSlots
                    )
                )
            }
        }
    }
}

// MARK: - Preview Item Loader

private struct PlannerPreviewItemLoaderView<Content: View>: View {
    private let planner: Planner
    private let settings: Settings
    private let content: (PlannerPreviewItems) -> Content

    init(
        planner: Planner,
        calendarService: CalendarService,
        settings: Settings,
        @ViewBuilder content: @escaping (PlannerPreviewItems) -> Content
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

        // Note: Unlimited so the preview can count the remaining plans.
        // Positions are per planner, so the events are sorted in memory.
        _plannerEvents = Query(
            filter: PlannerEvent.listEvents(on: startOfDay)
        )
    }

    @EnvironmentObject private var calendarService: CalendarService

    @Query private var plannerEvents: [PlannerEvent]

    @StateObject private var ekEventLoader: PlannerEkEventLoader

    private var startOfDay: DateInRegion {
        planner.startOfDay(settings: settings)
    }

    private var ekEventReloadKey: String {
        PlannerEkEventLoader.reloadKey(
            startOfDay: startOfDay,
            calendarService: calendarService
        )
    }

    /// Planner-owned events only. Legacy calendar copies are read directly from EventKit instead.
    private var sortedPlannerEventItems: [PlannerItem] {
        plannerEvents
            .filter { $0.eKEventContext == nil }
            .map { PlannerItem(plannerEvent: $0, startOfDay: startOfDay) }
            .sorted { PlannerItem.isOrderedBefore($0, $1) }
    }

    private var chipItems: [PlannerItem] {
        ekEventLoader.sortedChipEvents.compactMap {
            PlannerItem(ekEvent: $0, state: nil, startOfDay: startOfDay)
        }
    }

    // MARK: Body

    var body: some View {
        EkEventPlannerStateLoaderView(
            ekEvents: ekEventLoader.sortedListEvents,
            startOfDay: startOfDay
        ) { ekEventItems in
            // Note: Read-only. Unplaced occurrences are shown without creating planner states.
            PlannerRoutineEventLoaderView(
                planner: planner,
                startOfDay: startOfDay
            ) { routineEventItems in
                content(
                    PlannerPreviewItems(
                        sortedBirthdayItems: ekEventLoader.sortedBirthdayItems,
                        sortedChipItems: chipItems,
                        sortedEkEventItems: ekEventItems.sorted {
                            PlannerItem.isOrderedBefore($0, $1)
                        },
                        sortedPlannerEventItems: sortedPlannerEventItems,
                        sortedRoutineEventItems: routineEventItems.sorted {
                            PlannerItem.isOrderedBefore($0, $1)
                        }
                    )
                )
            }
        }
        .onChange(of: ekEventReloadKey) { _, _ in
            ekEventLoader.update(startOfDay: startOfDay)
        }
    }
}
