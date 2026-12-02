//
//  PlannerWeatherPrefetcher.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import SwiftData
import SwiftUI

/// Keeps weather stored for every day in the forecast window, so weather views only read it.
///
/// Syncs when the app becomes active, when any day's location or date changes (planner, trip,
/// or home location edits, CloudKit syncs, midnight), and on refresh. Stale or missing weather
/// is fetched, at most one request per location.
struct PlannerWeatherPrefetcherView: View {
    let settings: Settings

    @EnvironmentObject private var todayService: TodayService

    private var forecastDatestamps: [String] {
        Array(
            todayService.next30Datestamps.prefix(
                PlannerWeatherService.FORECAST_DAY_COUNT
            )
        )
    }

    // MARK: Body

    var body: some View {
        WeatherWindowSyncView(
            datestamps: forecastDatestamps,
            settings: settings
        )
    }
}

// MARK: - Window Sync

private struct WeatherWindowSyncView: View {
    private let datestamps: [String]
    private let settings: Settings

    init(datestamps: [String], settings: Settings) {
        self.datestamps = datestamps
        self.settings = settings

        _planners = Query(
            filter: #Predicate<Planner> {
                datestamps.contains($0.datestamp)
            }
        )
    }

    @Environment(\.scenePhase) private var scenePhase

    @EnvironmentObject private var weatherService: PlannerWeatherService
    @EnvironmentObject private var todayService: TodayService

    @Query private var planners: [Planner]

    // Note: Reading each planner's location here tracks planner, trip, and settings changes,
    // so the body re-runs and the sync ID changes whenever a day's location changes.
    private var targets: [WeatherSyncTarget] {
        WeatherSyncTarget.targets(
            for: datestamps,
            planners: planners,
            settings: settings
        )
    }

    // MARK: Body

    var body: some View {
        Color.clear

            // MARK: Sync on launch, location or date change, midnight, or refresh.

            .task(id: syncId(targets)) {
                sync(targets)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    sync(targets)
                }
            }
    }

    // MARK: Functions

    private func sync(_ targets: [WeatherSyncTarget]) {
        weatherService.syncIfNeeded(
            targets,
            todaystamp: todayService.todaystamp
        )
    }

    private func syncId(_ targets: [WeatherSyncTarget]) -> String {
        targets.map(\.locationDateId).joined(separator: "|")
            + "_\(todayService.todaystamp)_\(weatherService.refreshToken)"
    }
}
