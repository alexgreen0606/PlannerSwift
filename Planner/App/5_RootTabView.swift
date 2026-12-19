//
//  5_RootTabView.swift
//  Planner
//
//  Created by Alex Green on 12/1/25.
//

import SwiftUI

struct RootTabView: View {
    private let settings: Settings

    init(settings: Settings) {
        self.settings = settings

        // Date picker -> 5 minute intervals.
        UIDatePicker.appearance().minuteInterval = 5

        // Navigation titles -> rounded fonts.
        if var descriptor =
            UIFontDescriptor
            .preferredFontDescriptor(withTextStyle: .largeTitle)
            .withDesign(.rounded)
        {
            descriptor = descriptor.addingAttributes([
                .traits: [
                    UIFontDescriptor.TraitKey.weight: UIFont.Weight.heavy
                ]
            ])

            UINavigationBar.appearance().largeTitleTextAttributes = [
                .font: UIFont(
                    descriptor: descriptor,
                    size: descriptor.pointSize
                )
            ]
        }

        // Navigation subtitles -> rounded fonts.
        if var descriptor =
            UIFontDescriptor
            .preferredFontDescriptor(withTextStyle: .headline)
            .withDesign(.rounded)
        {
            descriptor = descriptor.addingAttributes([
                .traits: [
                    UIFontDescriptor.TraitKey.weight: UIFont.Weight.heavy
                ]
            ])

            UINavigationBar.appearance().titleTextAttributes = [
                .font: UIFont(
                    descriptor: descriptor,
                    size: descriptor.pointSize
                )
            ]
        }
    }

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @EnvironmentObject private var todayService: TodayService
    @EnvironmentObject private var plannerListService: PlannerListService
    @EnvironmentObject private var plannerCoverStore: PlannerCoverStore

    @State private var selectedTab: TabId = .planner

    /// Whether today's launch cover has been handled, so it only opens once.
    @State private var hasHandledLaunchCover = false


    @Namespace private var namespace

    // MARK: Body

    var body: some View {
        TabView(
            selection: $selectedTab.onUpdate { oldTab, newTab in
                // Re-tapping the Planner tab returns the calendar to this month.
                if newTab == .planner && oldTab == .planner {
                    plannerListService.scrollToToday()
                }
            }
        ) {
            Tab("", systemImage: "list.bullet", value: .checklists) {
                ChecklistsTabView(settings: settings)
            }

            Tab("", systemImage: "suitcase", value: .trips) {
                TripRootView(settings: settings, namespace: namespace)
            }

            Tab(
                "",
                systemImage: todayService.todaystamp.calendarSymbolName,
                value: .planner,
                role: {
                    if #available(iOS 27, *) {
                        .prominent
                    } else {
                        nil
                    }
                }()
            ) {
                PlannerTabRootView(
                    settings: settings,
                    namespace: namespace
                )
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .accentColor(accentColor.swiftUiColor)
        .onAppear(perform: openTodayOnLaunch)

        // MARK: Weather Prefetch
        .background {
            PlannerWeatherPrefetcherView(settings: settings)
        }

        // MARK: Planner Cover
        .fullScreenCover(item: $plannerCoverStore.context) { context in
            PlannerCoverView(
                context: context,
                settings: settings,
                namespace: namespace
            )
            .interactiveDismissDisabled(true)
            .demoStatusBarHidden()
        }
    }

    // MARK: Functions

    /// Opens today's planner instantly, so the app launches straight into it.
    ///
    /// Note: The tabs stay visible underneath, since a hidden cell can't be zoomed back into. The
    /// cover only targets today's cell once it has settled (see `PlannerCoverView`).
    private func openTodayOnLaunch() {
        guard !hasHandledLaunchCover else { return }
        hasHandledLaunchCover = true

        guard plannerCoverStore.opensTodayOnLaunch else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true

        withTransaction(transaction) {
            plannerCoverStore.context = PlannerCoverContext(
                datestamp: todayService.todaystamp,
                isLaunch: true
            )
        }
    }
}

// MARK: - Planner Cover

/// The planner opened over the tabs. Zooms back into the cell of the day on screen when dismissed.
///
/// Note: Tracks the visible day itself rather than in a shared store, so turning the day doesn't
/// update every view observing that store.
private struct PlannerCoverView: View {
    let context: PlannerCoverContext
    let settings: Settings
    let namespace: Namespace.ID

    @EnvironmentObject private var plannerCoverStore: PlannerCoverStore
    @EnvironmentObject private var plannerListService: PlannerListService

    /// The day on screen, once the user has swiped away from the opened day.
    @State private var visibleDatestamp: String?

    /// Whether the launch cover may target today's cell. See `zoomSourceId`.
    @State private var isLaunchSourceSettled = false

    /// How long today's cell is given to settle after appearing (ex: the calendar scrolling to it).
    private let LAUNCH_SOURCE_SETTLE_DELAY: Duration = .milliseconds(150)

    /// The cell of the day on screen (in the calendar, planner list, or a trip).
    private var zoomSourceId: String {
        // Note: At launch, the cover opens before today's cell is in place (the calendar is still
        // scrolling to this week, or the list is still loading). The zoom uses the cell's position
        // from when its source ID was set, so it targets no cell until today's has settled.
        if context.isLaunch && !isLaunchSourceSettled {
            return "launch-placeholder"
        }

        return visibleDatestamp ?? context.datestamp
    }

    var body: some View {
        PlannerRootView(
            initialDatestamp: context.datestamp,
            settings: settings,
            onVisibleDatestampChange: { datestamp in
                visibleDatestamp = datestamp
                plannerListService.focusCalendar(on: datestamp)
            }
        )
        .id(context.datestamp)
        .navigationTransition(
            .zoom(
                sourceID: zoomSourceId,
                in: namespace
            )
        )
        .task(id: plannerCoverStore.isTodaySourceReady) {
            guard context.isLaunch, plannerCoverStore.isTodaySourceReady else { return }

            try? await Task.sleep(for: LAUNCH_SOURCE_SETTLE_DELAY)
            isLaunchSourceSettled = true
        }
    }
}

// MARK: - Tab ID

private enum TabId {
    case planner
    case trips
    case checklists
}
