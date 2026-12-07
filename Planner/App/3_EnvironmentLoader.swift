//
//  3_EnvironmentLoader.swift
//  Planner
//
//  Created by Alex Green on 7/15/26.
//

import Combine
import SwiftData
import SwiftUI

struct EnvironmentLoaderView: View {
    private let settings: Settings

    init(
        modelContext: ModelContext,
        settings: Settings
    ) {
        self.settings = settings

        // Note: The autoclosure only runs once, so the services are built a single time even though
        // this init re-runs whenever `Settings` changes.
        self._services = StateObject(
            wrappedValue: AppServices(
                modelContext: modelContext,
                settings: settings
            )
        )
    }

    @EnvironmentObject private var locationService: LocationService

    @StateObject private var services: AppServices

    // MARK: - Body

    var body: some View {
        OnboardingView(
            locationService: locationService,
            settings: settings
        )
        .environmentObject(services.plannerCoverStore)
        .environmentObject(services.calendarService)
        .environmentObject(services.todayService)
        .environmentObject(services.plannerListService)
        .environmentObject(services.plannerWeatherService)
    }
}

// MARK: - App Services

/// Builds the app's services together, since some depend on others.
/// Note: Never publishes. Views observe each service directly through the environment.
@MainActor
private final class AppServices: ObservableObject {
    let plannerCoverStore: PlannerCoverStore
    let calendarService: CalendarService
    let todayService: TodayService
    let plannerListService: PlannerListService
    let plannerWeatherService: PlannerWeatherService

    init(modelContext: ModelContext, settings: Settings) {
        calendarService = CalendarService(settings: settings)
        todayService = TodayService(
            settings: settings,
            modelContext: modelContext
        )
        plannerCoverStore = PlannerCoverStore(settings: settings)
        plannerListService = PlannerListService(
            modelContext: modelContext,
            calendarService: calendarService,
            todayService: todayService,
            settings: settings
        )
        #if DEBUG
            plannerWeatherService = PlannerWeatherService(
                modelContext: modelContext,
                forecastProvider: DemoData.isEnabled
                    ? DemoForecastProvider() : WeatherKitForecastProvider()
            )
        #else
            plannerWeatherService = PlannerWeatherService(
                modelContext: modelContext
            )
        #endif
    }
}
