//
//  PlannerWeatherService.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import Combine
import CoreLocation
import SwiftData
import SwiftDate
import SwiftUI

/// Syncs daily forecasts into SwiftData.
/// `PlannerWeatherPrefetcherView` syncs the whole forecast window up front, so weather views only read.
@MainActor
final class PlannerWeatherService: ObservableObject {
    /// WeatherKit's daily forecast covers today plus the next 9 days.
    nonisolated static let FORECAST_DAY_COUNT = 10

    private let modelContext: ModelContext
    private let forecastProvider: any DailyForecastProvider

    init(
        modelContext: ModelContext,
        forecastProvider: any DailyForecastProvider = WeatherKitForecastProvider(),
        userDefaults: UserDefaults = .standard
    ) {
        self.modelContext = modelContext
        self.forecastProvider = forecastProvider
        self._lastRefresh = AppStorage(
            wrappedValue: 0,
            "lastRefresh",
            store: userDefaults
        )
    }

    /// Any forecast fetched before this time is treated as stale.
    @AppStorage("lastRefresh") private var lastRefresh: Double = 0

    /// Coordinate IDs with a forecast request in flight.
    /// One request returns the full daily forecast, so concurrent requests for the same location are skipped.
    private(set) var syncingCoordinateIds: Set<String> = []

    /// Incremented on refresh so the prefetcher re-runs its sync.
    @Published private(set) var refreshToken = 0

    // MARK: - Synchronization

    /// Syncs each target whose stored weather is missing or stale.
    /// One request returns the full forecast, so each location is fetched at most once.
    /// - Returns: The sync tasks started, one per fetched location.
    @discardableResult
    func syncIfNeeded(
        _ targets: [WeatherSyncTarget],
        todaystamp: String
    ) -> [Task<Void, Never>] {
        // Note: A location's first stale day starts its fetch. Its later days are skipped while
        // that fetch is in flight, and the fetch fills them too.
        targets.compactMap { target in
            syncIfNeeded(
                location: target.location,
                startOfDay: target.startOfDay,
                datestamp: target.datestamp,
                todaystamp: todaystamp
            )
        }
    }

    /// Fetches the forecast for `location` if the planner is within the forecast window
    /// and its stored weather is missing or stale.
    /// - Returns: The sync task, or nil if no sync was needed.
    @discardableResult
    func syncIfNeeded(
        location: Location,
        startOfDay: DateInRegion,
        datestamp: String,
        todaystamp: String
    ) -> Task<Void, Never>? {
        let coordinateId = location.coordinateId

        guard
            datestamp.isWithinNext(
                days: Self.FORECAST_DAY_COUNT,
                todaystamp: todaystamp
            ),
            !syncingCoordinateIds.contains(coordinateId),
            modelContext.getPlannerWeather(
                for: startOfDay.date,
                at: coordinateId
            ).needsRefresh(lastRefresh: lastRefresh)
        else { return nil }

        syncingCoordinateIds.insert(coordinateId)

        let clLocation = CLLocation(
            latitude: location.latitude,
            longitude: location.longitude
        )
        let region = startOfDay.region

        return Task {
            defer { syncingCoordinateIds.remove(coordinateId) }

            do {
                let forecasts = try await forecastProvider.dailyForecast(
                    for: clLocation
                )

                modelContext.savePlannerWeather(
                    forecasts,
                    at: coordinateId,
                    in: region
                )
            } catch {
                print("ERROR PlannerWeatherService syncIfNeeded: \(error)")
            }
        }
    }

    // MARK: - Refresh

    /// Marks all existing forecasts stale and re-syncs the forecast window.
    /// Note: Only refresh when you expect external data to have changed.
    func refresh() {
        lastRefresh = Date.now.timeIntervalSince1970
        refreshToken += 1
    }
}
