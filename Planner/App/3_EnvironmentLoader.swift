//
//  3_EnvironmentLoader.swift
//  Planner
//
//  Created by Alex Green on 7/15/26.
//

import SwiftData
import SwiftUI

struct EnvironmentLoaderView: View {
    private let settings: Settings

    init(
        modelContext: ModelContext,
        settings: Settings
    ) {
        self.settings = settings

        let calendarService = CalendarService(settings: settings)
        let todayService = TodayService(
            settings: settings,
            modelContext: modelContext
        )
        let plannerCoverStore = PlannerCoverStore(settings: settings)

        self._plannerListService = StateObject(
            wrappedValue: PlannerListService(
                modelContext: modelContext,
                calendarService: calendarService,
                todayService: todayService,
                settings: settings
            )
        )

        self._plannerWeatherService = StateObject(
            wrappedValue: PlannerWeatherService(modelContext: modelContext)
        )
        
        self._plannerCoverStore = StateObject(
            wrappedValue: plannerCoverStore
        )
        
        self._calendarService = StateObject(
            wrappedValue: calendarService
        )
        
        self._todayService = StateObject(
            wrappedValue: todayService
        )
    }

    @EnvironmentObject private var locationService: LocationService

    @StateObject private var plannerCoverStore: PlannerCoverStore
    @StateObject private var calendarService: CalendarService
    @StateObject private var todayService: TodayService
    @StateObject private var plannerListService: PlannerListService
    @StateObject private var plannerWeatherService: PlannerWeatherService

    // MARK: - Body

    var body: some View {
        OnboardingView(
            locationService: locationService,
            settings: settings
        )
        .environmentObject(plannerCoverStore)
        .environmentObject(calendarService)
        .environmentObject(todayService)
        .environmentObject(plannerListService)
        .environmentObject(plannerWeatherService)
    }
}
