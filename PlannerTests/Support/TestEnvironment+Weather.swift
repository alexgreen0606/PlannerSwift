//
//  TestEnvironment+Weather.swift
//  PlannerTests
//

import CoreLocation
import Foundation
import SwiftData
import SwiftDate

@testable import Planner

/// Stands in for WeatherKit. Records each request and returns a forecast built from `makeForecasts`.
actor FakeForecastProvider: DailyForecastProvider {
    struct FakeError: Error {}

    private(set) var requests: [CLLocationCoordinate2D] = []
    private var makeForecasts: @Sendable () -> [DailyForecast]
    private var shouldFail = false

    init(makeForecasts: @escaping @Sendable () -> [DailyForecast]) {
        self.makeForecasts = makeForecasts
    }

    var requestCount: Int { requests.count }

    func setShouldFail(_ shouldFail: Bool) {
        self.shouldFail = shouldFail
    }

    func setForecasts(_ makeForecasts: @escaping @Sendable () -> [DailyForecast]) {
        self.makeForecasts = makeForecasts
    }

    func dailyForecast(for location: CLLocation) async throws -> [DailyForecast] {
        requests.append(location.coordinate)
        if shouldFail { throw FakeError() }
        return makeForecasts()
    }
}

/// A weather service wired to a fake provider and isolated defaults.
@MainActor
struct WeatherTestHarness {
    let env: TestEnvironment
    let provider: FakeForecastProvider
    let defaults: UserDefaults
    let service: PlannerWeatherService
    let home: Location

    init(highTemp: Double = 70) throws {
        env = try TestEnvironment()

        // Use the device time zone so datestamps line up with `TodayService`.
        home = Location(
            name: "Home",
            latitude: 40.7128,
            longitude: -74.0060,
            timeZoneIdentifier: TimeZone.current.identifier
        )
        env.context.insert(home)
        env.settings.homeLocation = home

        let todayStartOfDay = env.todayStartOfDay
        provider = FakeForecastProvider {
            WeatherTestHarness.forecasts(from: todayStartOfDay, highTemp: highTemp)
        }

        defaults = UserDefaults(suiteName: "WeatherTests-\(UUID().uuidString)")!
        service = PlannerWeatherService(
            modelContext: env.context,
            forecastProvider: provider,
            userDefaults: defaults
        )
    }

    /// A new service sharing this harness's provider and defaults (simulates an app relaunch).
    func makeService() -> PlannerWeatherService {
        PlannerWeatherService(
            modelContext: env.context,
            forecastProvider: provider,
            userDefaults: defaults
        )
    }

    /// A full WeatherKit-style daily forecast: today plus the following days.
    nonisolated static func forecasts(
        from todayStartOfDay: DateInRegion,
        highTemp: Double,
        dayCount: Int = PlannerWeatherService.FORECAST_DAY_COUNT
    ) -> [DailyForecast] {
        (0..<dayCount).map { offset in
            DailyForecast(
                date: (todayStartOfDay + offset.days).date,
                symbolName: "sun.max",
                condition: "Clear",
                highTemp: highTemp,
                lowTemp: highTemp - 20
            )
        }
    }

    // MARK: - Actions

    /// Calls `syncIfNeeded` for the planner `days` from today at `location` (home by default).
    @discardableResult
    func sync(
        daysFromToday days: Int,
        at location: Location? = nil,
        using service: PlannerWeatherService? = nil
    ) -> Task<Void, Never>? {
        let planner = env.planner(daysFromToday: days)
        return (service ?? self.service).syncIfNeeded(
            location: location ?? home,
            startOfDay: planner.startOfDay(settings: env.settings),
            datestamp: planner.datestamp,
            todaystamp: env.todaystamp
        )
    }

    /// Builds the forecast window's targets and syncs them, like the prefetcher does.
    @discardableResult
    func syncWindow() -> [Task<Void, Never>] {
        service.syncIfNeeded(windowTargets(), todaystamp: env.todaystamp)
    }

    /// Syncs the forecast window and waits for every fetch to finish.
    func syncWindowAndWait() async {
        for task in syncWindow() { await task.value }
    }

    func windowTargets() -> [WeatherSyncTarget] {
        let datestamps = (0..<PlannerWeatherService.FORECAST_DAY_COUNT).map {
            env.datestamp(daysFromToday: $0)
        }
        let planners = (try? env.context.fetch(FetchDescriptor<Planner>())) ?? []
        return WeatherSyncTarget.targets(
            for: datestamps,
            planners: planners,
            settings: env.settings
        )
    }

    /// Syncs and waits for the fetch to finish.
    func syncAndWait(daysFromToday days: Int, at location: Location? = nil) async {
        await sync(daysFromToday: days, at: location)?.value
    }

    // MARK: - Inspection

    func weather(daysFromToday days: Int, at location: Location? = nil) -> PlannerWeather? {
        env.context.getPlannerWeather(
            for: env.planner(daysFromToday: days).startOfDay(settings: env.settings).date,
            at: (location ?? home).coordinateId
        )
    }

    func weatherRecordCount() -> Int {
        (try? env.context.fetchCount(FetchDescriptor<PlannerWeather>())) ?? 0
    }

    func makeLocation(name: String, latitude: Double, longitude: Double) -> Location {
        let location = Location(
            name: name,
            latitude: latitude,
            longitude: longitude,
            timeZoneIdentifier: TimeZone.current.identifier
        )
        env.context.insert(location)
        return location
    }
}
