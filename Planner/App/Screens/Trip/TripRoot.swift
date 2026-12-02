//
//  TripRoot.swift
//  Planner
//
//  Created by Alex Green on 11/10/26.
//

import SwiftData
import SwiftDate
import SwiftUI

struct TripRootView: View {
    let settings: Settings
    let namespace: Namespace.ID

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue


    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService
    @EnvironmentObject private var locationService: LocationService
    @EnvironmentObject private var plannerListService: PlannerListService
    @EnvironmentObject private var plannerWeatherService: PlannerWeatherService
    
    @State private var expandedTripIds: Set<PersistentIdentifier> = []

    @State private var tripSheetContext: TripSheetContext? = nil

    // MARK: - Body

    var body: some View {
        NavigationStack {
            TripsContextLoaderView(todaystamp: todayService.todaystamp) {
                context in
                ScrollViewReader { scrollProxy in
                    List {
                        UpcomingTripsView(
                            tripSheetContext: $tripSheetContext,
                            expandedTripIds: $expandedTripIds,
                            tripsContext: context,
                            settings: settings,
                            namespace: namespace
                        )
                    }
                    .listStyle(.plain)
                    .refreshable {
                        calendarService.loadCalendars()
                        locationService.loadDeviceLocation()
                        plannerWeatherService.refresh()
                        plannerListService.loadPlannerList()
                    }
                    .background(Color.appBackground)
                    .safeAreaPadding(.bottom, 32)
                    .overlay {
                        if context.sortedTrips.isEmpty {
                            EmptyLabel("No upcoming trips")
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            PageTitle("Trips")
                                .frame(width: 200, alignment: .leading)
                        }
                        .sharedBackgroundVisibility(.hidden)

                        createTripButton
                    }

                    // MARK: Scroll to expanded trips.

                    .onChange(of: expandedTripIds) {
                        oldIds,
                        newIds in
                        scrollProxy.scrollToNewItem(
                            oldItems: oldIds,
                            newItems: newIds,
                            getId: { $0 }
                        )
                    }
                }
            }

            // MARK: Trip Form

            .sheet(item: $tripSheetContext) { context in
                let form = TripFormView(
                    sourceTrip: context.trip,
                    settings: settings,
                    onSave: { expandedTripIds.insert($0.id) }
                )

                if let trip = context.trip {
                    form.navigationTransition(
                        .zoom(
                            sourceID: trip.transitionId,
                            in: namespace
                        )
                    )
                } else {
                    form
                }
            }
        }
    }

    // MARK: - Toolbars

    private var createTripButton: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Create Trip", systemImage: "plus") {
                tripSheetContext = TripSheetContext()
            }
        }
    }
}
