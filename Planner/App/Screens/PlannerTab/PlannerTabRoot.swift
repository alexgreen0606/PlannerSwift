//
//  PlannerTabRoot.swift
//  Planner
//
//  Created by Alex Green on 11/27/26.
//

import SwiftUI

/// The prominent Planner tab. Switches between the planner list and the calendar.
struct PlannerTabRootView: View {
    let settings: Settings
    let namespace: Namespace.ID

    @AppStorage("plannerTabMode") private var mode: PlannerTabMode = .list

    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var locationService: LocationService
    @EnvironmentObject private var plannerListService: PlannerListService
    @EnvironmentObject private var plannerWeatherService: PlannerWeatherService

    @State private var navigationPath = NavigationPath()

    @FocusState private var isSearchFocused: Bool

    // MARK: - Body

    var body: some View {
        NavigationStack(path: $navigationPath) {
            PlannerSearchWrapperView(
                isSearchFocused: $isSearchFocused
            ) {
                content
                    .toolbar {
                        PlannerSearchToolbarView(
                            isSearchFocused: $isSearchFocused,
                            settings: settings
                        )

                        ToolbarItem(placement: .topBarTrailing) {
                            Button("", systemImage: mode.toggleSystemImageName)
                            {
                                // Note: Animated by `content`, since @AppStorage
                                // doesn't reliably carry a withAnimation transaction.
                                mode = mode.toggled
                            }
                        }

                        ToolbarSpacer(.fixed, placement: .topBarTrailing)

                        ToolbarItem(placement: .topBarTrailing) {
                            overflowMenu
                        }
                    }
            }
            .navigationDestination(for: PlannerTabPageId.self) {
                destination in
                switch destination {
                case .settings:
                    SettingsRootView(
                        settings: settings,
                        namespace: namespace
                    )
                }
            }
        }
    }

    // MARK: - View Builders

    /// Infrequent actions, kept out of the way of the main toolbar.
    private var overflowMenu: some View {
        Menu {
            Button("Refresh", systemImage: "arrow.clockwise") {
                refresh()
            }

            Divider()

            Button("Settings", systemImage: "gear") {
                isSearchFocused = false
                navigationPath.append(PlannerTabPageId.settings)
            }
        } label: {
            Image(systemName: "ellipsis")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .list:
            PlannerListView(
                settings: settings,
                namespace: namespace
            )
        case .calendar:
            PlannerCalendarView(settings: settings, namespace: namespace)
        }
    }

    // MARK: - Functions

    /// Mirrors the planner list's pull-to-refresh.
    private func refresh() {
        calendarService.loadCalendars()
        locationService.loadDeviceLocation()
        plannerWeatherService.refresh()
        plannerListService.loadPlannerList()
    }
}

// MARK: - Tab Mode

/// Which view the Planner tab is showing.
private enum PlannerTabMode: String {
    case list
    case calendar

    var toggled: PlannerTabMode {
        switch self {
        case .list: .calendar
        case .calendar: .list
        }
    }

    /// The toggle shows the view it switches to.
    var toggleSystemImageName: String {
        switch self {
        case .list: "calendar"
        case .calendar: "text.line.magnify"
        }
    }
}

// MARK: - Page ID

private enum PlannerTabPageId: Hashable {
    case settings
}
