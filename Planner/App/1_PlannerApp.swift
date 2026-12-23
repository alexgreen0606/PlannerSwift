//
//  1_PlannerApp.swift
//  Planner
//
//  Created by Alex Green on 12/1/25.
//

import SwiftData
import SwiftUI

@main
struct PlannerApp: App {

    private let modelContainer: ModelContainer = {
        // Note: Must exist before the container, which can start importing as soon as it's created.
        _ = CloudSyncMonitor.shared

        let schema = Schema([
            Planner.self,
            PlannerEvent.self,
            PlannerWeather.self,
            RoutineEventSeries.self,
            RoutineEventVersion.self,
            RoutineEventPlacement.self,
            RoutineEventPlannerState.self,
            EkEventPlannerState.self,
            ChecklistItem.self,
            Settings.self,
            Location.self,
            Trip.self,

            // Note: These are deprecated in favor of the new PlannerItem approach.
            EKEventContext.self,
            Routine.self,
            RoutineEvent.self,
            RoutineEventContext.self,
            RoutineEventRecordContext.self,
        ])

        let configuration = ModelConfiguration(
            schema: schema,
            cloudKitDatabase: .automatic
        )

        do {
            return try ModelContainer(
                for: schema,
                configurations: [configuration]
            )
        } catch {
            fatalError("1_PlannerApp init: \(error)")
        }
    }()

    @AppStorage("appColorScheme") private var appColorScheme = AppColorScheme
        .dark

    init() {
        // Note: Runs before any planner loads (see `migrateLegacySortDates`).
        modelContainer.mainContext.migrateLegacySortDates()

        #if DEBUG
            if DemoData.shouldSeed {
                DemoDataSeeder.seed(context: modelContainer.mainContext)
            }
        #endif
    }

    @StateObject private var locationService = LocationService()
    @StateObject private var locationSearchService = LocationSearchService()

    // MARK: - Body

    var body: some Scene {
        WindowGroup {
            SettingsLoaderView()
                .preferredColorScheme(appColorScheme.colorScheme)
                .environmentObject(locationService)
                .environmentObject(locationSearchService)
                .demoStatusBarHidden()
        }
        .modelContainer(modelContainer)
    }
}
