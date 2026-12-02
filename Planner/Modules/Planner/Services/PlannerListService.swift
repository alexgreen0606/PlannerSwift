//
//  PlannerListService.swift
//  Planner
//
//  Created by Alex Green on 4/14/26.
//

import Combine
import SwiftData
import SwiftUI

/// Owns the planner list's search state and results.
@MainActor
final class PlannerListService: ObservableObject {
    private let modelContext: ModelContext
    private let calendarService: CalendarService
    private let todayService: TodayService
    private let settings: Settings
    private let searchService: SearchService

    init(
        modelContext: ModelContext,
        calendarService: CalendarService,
        todayService: TodayService,
        settings: Settings
    ) {
        self.modelContext = modelContext
        self.calendarService = calendarService
        self.todayService = todayService
        self.settings = settings

        self.searchService = SearchService(
            modelContainer: modelContext.container
        )

        self.plannerListContext = PlannerListContext(
            structuredDatestamps: StructuredDatestampsContext(
                datestamps: todayService.next30Datestamps
            )
        )

        self.draftQuery = PlannerSearchQuery(
            text: "",
            calendarIds: []
        )
    }

    @Published var draftQuery: PlannerSearchQuery

    @Published private(set) var plannerListContext: PlannerListContext

    /// Incremented to scroll the calendar back to the current month.
    /// Note: The calendar tracks its scroll position locally, so scrolling never publishes here.
    @Published private(set) var scrollToTodayCount = 0

    func scrollToToday() {
        scrollToTodayCount += 1
    }

    var activeQuery: PlannerSearchQuery? {
        plannerListContext.query
    }

    // MARK: - Planner List Load/Search

    func loadPlannerList() {
        guard
            !calendarService.isOnboardingCalendars
        else { return }

        // No search params exist. Default the planner list and exit.
        guard !draftQuery.isDefault
        else {
            plannerListContext = PlannerListContext(
                structuredDatestamps: StructuredDatestampsContext(
                    datestamps: todayService.next30Datestamps
                )
            )

            return
        }

        modelContext.safeSave("PlannerListService loadPlannerList")

        Task {
            let searchResults = await searchService.search(
                query: draftQuery,
                plannerBounds: todayService.searchBounds,
                todaystamp: todayService.todaystamp,
                visibleCalendars: calendarService.sortedVisibleCalendars,
                ekEventStore: calendarService.ekEventStore,
                settings: settings
            )

            guard !Task.isCancelled else { return }

            // Return results so the UI can display them.
            withAnimation {
                self.plannerListContext = PlannerListContext(
                    structuredDatestamps: searchResults,
                    query: draftQuery
                )
            }
        }
    }
}
