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

        observeHiddenCalendars()
    }

    @Published var draftQuery: PlannerSearchQuery

    @Published private(set) var plannerListContext: PlannerListContext

    /// Incremented to scroll the calendar back to the current month.
    /// Note: The calendar tracks its scroll position locally, so scrolling never publishes here.
    @Published private(set) var scrollToTodayCount = 0

    /// The day of the planner most recently on screen. The calendar keeps that day's month showing
    /// underneath the planner, so closing it always zooms back into its cell.
    @Published private(set) var calendarFocusDatestamp: String?

    /// The search in flight, if any. A new load cancels the previous one so stale results never land.
    private(set) var searchTask: Task<Void, Never>?

    func scrollToToday() {
        scrollToTodayCount += 1
    }

    func focusCalendar(on datestamp: String) {
        guard datestamp != calendarFocusDatestamp else { return }
        calendarFocusDatestamp = datestamp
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
        searchTask?.cancel()
        searchTask = nil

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

        // Note: Read on the main actor. The search runs on its own actor, where the main
        // context's models (like `Settings`) must not be touched.
        let homeRegion = settings.homeRegion

        searchTask = Task {
            let searchResults = await searchService.search(
                query: draftQuery,
                plannerBounds: todayService.searchBounds,
                todaystamp: todayService.todaystamp,
                visibleCalendars: calendarService.sortedVisibleCalendars,
                calendarStore: calendarService.calendarStore,
                homeRegion: homeRegion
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

    // MARK: - Hidden Calendars

    /// Re-runs the active search whenever a calendar is shown or hidden in Settings, so the results
    /// only ever include events from visible calendars.
    private func observeHiddenCalendars() {
        withObservationTracking {
            _ = settings.hiddenCalendarIds
        } onChange: { [weak self] in
            // Note: Fires before the new value is set. Hop to the next main actor turn to read it.
            Task { @MainActor [weak self] in
                self?.handleHiddenCalendarsChange()
                self?.observeHiddenCalendars()
            }
        }
    }

    private func handleHiddenCalendarsChange() {
        // A hidden calendar can't stay in the filter, since the filter menu no longer lists it.
        draftQuery.calendarIds.subtract(settings.hiddenCalendarIds)

        if activeQuery != nil {
            loadPlannerList()
        }
    }
}
