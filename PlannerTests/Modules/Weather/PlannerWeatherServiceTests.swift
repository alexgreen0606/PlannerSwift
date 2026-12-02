//
//  PlannerWeatherServiceTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

@MainActor
@Suite("Weather Loading")
struct PlannerWeatherServiceTests {

    // MARK: - Forecast Window

    @Test(
        "Loads weather for a planner anywhere in WeatherKit's forecast window",
        arguments: 0..<PlannerWeatherService.FORECAST_DAY_COUNT
    )
    func loadsWithinForecastWindow(daysFromToday: Int) async throws {
        let harness = try WeatherTestHarness()

        let task = harness.sync(daysFromToday: daysFromToday)
        #expect(task != nil)
        await task?.value

        #expect(await harness.provider.requestCount == 1)

        let weather = try #require(harness.weather(daysFromToday: daysFromToday))
        #expect(weather.highTemp == 70)
        #expect(weather.symbolName == "sun.max")
    }

    @Test("Skips planners after the forecast window")
    func skipsAfterForecastWindow() async throws {
        let harness = try WeatherTestHarness()

        let task = harness.sync(daysFromToday: PlannerWeatherService.FORECAST_DAY_COUNT)

        #expect(task == nil)
        #expect(await harness.provider.requestCount == 0)
    }

    @Test("Skips planners in the past")
    func skipsPastPlanners() async throws {
        let harness = try WeatherTestHarness()

        #expect(harness.sync(daysFromToday: -1) == nil)
        #expect(await harness.provider.requestCount == 0)
    }

    @Test("One fetch fills weather for every day in the forecast")
    func oneFetchFillsEveryDay() async throws {
        let harness = try WeatherTestHarness()

        await harness.syncAndWait(daysFromToday: 0)

        for day in 0..<PlannerWeatherService.FORECAST_DAY_COUNT {
            #expect(harness.weather(daysFromToday: day) != nil, "Missing weather for day \(day)")
        }
        #expect(harness.weatherRecordCount() == PlannerWeatherService.FORECAST_DAY_COUNT)
        #expect(await harness.provider.requestCount == 1)
    }

    // MARK: - Freshness

    @Test("Skips loading when every day was loaded recently")
    func skipsRecentlyLoadedWeather() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncAndWait(daysFromToday: 0)

        // Every planner in the window, including the one that triggered the fetch, is fresh.
        for day in 0..<PlannerWeatherService.FORECAST_DAY_COUNT {
            #expect(harness.sync(daysFromToday: day) == nil, "Day \(day) re-fetched")
        }
        #expect(await harness.provider.requestCount == 1)
    }

    @Test("Re-fetches stale weather and updates the existing record in place")
    func refetchesStaleWeather() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncAndWait(daysFromToday: 2)

        let weather = try #require(harness.weather(daysFromToday: 2))
        weather.fetchedAt = Date.now.addingTimeInterval(-2 * 60 * 60)

        let todayStartOfDay = harness.env.todayStartOfDay
        await harness.provider.setForecasts {
            WeatherTestHarness.forecasts(from: todayStartOfDay, highTemp: 85)
        }

        let task = harness.sync(daysFromToday: 2)
        #expect(task != nil)
        await task?.value

        #expect(await harness.provider.requestCount == 2)
        #expect(harness.weather(daysFromToday: 2) === weather)
        #expect(weather.highTemp == 85)
        #expect(weather.fetchedAt.timeIntervalSinceNow > -60)
        #expect(harness.weatherRecordCount() == PlannerWeatherService.FORECAST_DAY_COUNT)
    }

    @Test("Weather fetched under an hour ago is still fresh")
    func weatherUnderAnHourIsFresh() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncAndWait(daysFromToday: 0)

        try #require(harness.weather(daysFromToday: 0)).fetchedAt =
            Date.now.addingTimeInterval(-59 * 60)

        #expect(harness.sync(daysFromToday: 0) == nil)
    }

    // MARK: - Refresh

    @Test("Refreshing marks loaded weather stale so it re-fetches")
    func refreshRefetches() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncAndWait(daysFromToday: 0)
        #expect(harness.sync(daysFromToday: 0) == nil)

        harness.service.refresh()

        let task = harness.sync(daysFromToday: 0)
        #expect(task != nil)
        await task?.value

        #expect(await harness.provider.requestCount == 2)
        #expect(harness.weatherRecordCount() == PlannerWeatherService.FORECAST_DAY_COUNT)
    }

    @Test("Weather fetched after a refresh is fresh again")
    func weatherAfterRefreshIsFresh() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncAndWait(daysFromToday: 0)

        harness.service.refresh()
        await harness.syncAndWait(daysFromToday: 0)

        #expect(harness.sync(daysFromToday: 5) == nil)
        #expect(await harness.provider.requestCount == 2)
    }

    @Test("Refreshing bumps the token that re-runs visible weather loaders")
    func refreshBumpsToken() throws {
        let harness = try WeatherTestHarness()
        let initialToken = harness.service.refreshToken

        harness.service.refresh()
        harness.service.refresh()

        #expect(harness.service.refreshToken == initialToken + 2)
    }

    @Test("A refresh persists across app launches")
    func refreshPersists() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncAndWait(daysFromToday: 0)

        harness.service.refresh()

        let relaunchedService = harness.makeService()
        let task = harness.sync(daysFromToday: 0, using: relaunchedService)
        #expect(task != nil)
        await task?.value
    }

    // MARK: - Deduplication

    @Test("Only one request runs at a time per location")
    func dedupesConcurrentRequests() async throws {
        let harness = try WeatherTestHarness()

        let first = harness.sync(daysFromToday: 0)
        let second = harness.sync(daysFromToday: 4)

        #expect(first != nil)
        #expect(second == nil)
        #expect(harness.service.syncingCoordinateIds == [harness.home.coordinateId])

        await first?.value

        #expect(harness.service.syncingCoordinateIds.isEmpty)
        #expect(await harness.provider.requestCount == 1)
        #expect(harness.weather(daysFromToday: 4) != nil)
    }

    @Test("Different locations load independently")
    func differentLocationsLoadIndependently() async throws {
        let harness = try WeatherTestHarness()
        let tripLocation = harness.makeLocation(name: "Paris", latitude: 48.8566, longitude: 2.3522)

        let homeTask = harness.sync(daysFromToday: 1)
        let tripTask = harness.sync(daysFromToday: 1, at: tripLocation)
        #expect(homeTask != nil)
        #expect(tripTask != nil)
        await homeTask?.value
        await tripTask?.value

        #expect(await harness.provider.requestCount == 2)
        #expect(harness.weather(daysFromToday: 1) != nil)
        #expect(harness.weather(daysFromToday: 1, at: tripLocation) != nil)
        #expect(harness.weather(daysFromToday: 1) !== harness.weather(daysFromToday: 1, at: tripLocation))
        #expect(harness.weatherRecordCount() == 2 * PlannerWeatherService.FORECAST_DAY_COUNT)
    }

    @Test("Changing a planner's location loads weather for the new location")
    func newLocationLoads() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncAndWait(daysFromToday: 3)

        let newLocation = harness.makeLocation(name: "Tokyo", latitude: 35.6762, longitude: 139.6503)
        harness.env.planner(daysFromToday: 3).location = newLocation

        let task = harness.sync(daysFromToday: 3, at: newLocation)
        #expect(task != nil)
        await task?.value

        #expect(harness.weather(daysFromToday: 3, at: newLocation) != nil)
        #expect(await harness.provider.requestCount == 2)
    }

    // MARK: - Forecast Window Prefetch

    @Test("Prefetching the window makes one request when every day is at home")
    func windowPrefetchOneRequest() async throws {
        let harness = try WeatherTestHarness()

        await harness.syncWindowAndWait()

        #expect(await harness.provider.requestCount == 1)
        for day in 0..<PlannerWeatherService.FORECAST_DAY_COUNT {
            #expect(harness.weather(daysFromToday: day) != nil, "Missing weather for day \(day)")
        }
    }

    @Test("Prefetching a fresh window makes no requests")
    func windowPrefetchSkipsFresh() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncWindowAndWait()

        #expect(harness.syncWindow().isEmpty)
        #expect(await harness.provider.requestCount == 1)
    }

    @Test("Prefetching makes one request per location in the window")
    func windowPrefetchPerLocation() async throws {
        let harness = try WeatherTestHarness()
        let paris = harness.makeLocation(name: "Paris", latitude: 48.8566, longitude: 2.3522)

        let trip = Trip()
        harness.env.context.insert(trip)
        trip.location = paris
        for day in 3...5 {
            harness.env.planner(daysFromToday: day).trip = trip
        }

        await harness.syncWindowAndWait()

        #expect(await harness.provider.requestCount == 2)
        #expect(harness.weather(daysFromToday: 4, at: paris) != nil)
        #expect(harness.weather(daysFromToday: 0) != nil)
    }

    @Test("A day moved to a new location is fetched on the next prefetch")
    func windowPrefetchAfterLocationChange() async throws {
        let harness = try WeatherTestHarness()
        await harness.syncWindowAndWait()

        let tokyo = harness.makeLocation(name: "Tokyo", latitude: 35.6762, longitude: 139.6503)
        harness.env.planner(daysFromToday: 2).location = tokyo

        await harness.syncWindowAndWait()

        #expect(await harness.provider.requestCount == 2)
        #expect(harness.weather(daysFromToday: 2, at: tokyo) != nil)
    }

    // MARK: - Window Targets

    @Test("Days resolve to their planner, trip, or home location")
    func windowTargetsResolveLocations() throws {
        let harness = try WeatherTestHarness()
        let paris = harness.makeLocation(name: "Paris", latitude: 48.8566, longitude: 2.3522)
        let tokyo = harness.makeLocation(name: "Tokyo", latitude: 35.6762, longitude: 139.6503)

        let trip = Trip()
        harness.env.context.insert(trip)
        trip.location = paris
        harness.env.planner(daysFromToday: 1).trip = trip
        harness.env.planner(daysFromToday: 2).location = tokyo

        let targets = harness.windowTargets()

        #expect(targets.count == PlannerWeatherService.FORECAST_DAY_COUNT)
        #expect(targets[0].location === harness.home)
        #expect(targets[1].location === paris)
        #expect(targets[2].location === tokyo)
        #expect(targets.last?.datestamp == harness.env.datestamp(daysFromToday: 9))
    }

    @Test("Days without a location are skipped")
    func windowTargetsSkipMissingLocation() throws {
        let harness = try WeatherTestHarness()
        harness.env.settings.homeLocation = nil

        #expect(harness.windowTargets().isEmpty)
    }

    // MARK: - Failures

    @Test("A failed fetch saves nothing and retries on the next sync")
    func failedFetchRetries() async throws {
        let harness = try WeatherTestHarness()
        await harness.provider.setShouldFail(true)

        await harness.syncAndWait(daysFromToday: 0)

        #expect(harness.weatherRecordCount() == 0)
        #expect(harness.service.syncingCoordinateIds.isEmpty)

        await harness.provider.setShouldFail(false)

        let retry = harness.sync(daysFromToday: 0)
        #expect(retry != nil)
        await retry?.value

        #expect(await harness.provider.requestCount == 2)
        #expect(harness.weather(daysFromToday: 0) != nil)
    }

    @Test("A day missing from the forecast is fetched again when shown")
    func missingDayRefetches() async throws {
        let harness = try WeatherTestHarness()
        let todayStartOfDay = harness.env.todayStartOfDay
        await harness.provider.setForecasts {
            WeatherTestHarness.forecasts(from: todayStartOfDay, highTemp: 70, dayCount: 3)
        }

        await harness.syncAndWait(daysFromToday: 0)

        #expect(harness.weather(daysFromToday: 5) == nil)

        let task = harness.sync(daysFromToday: 5)
        #expect(task != nil)
        await task?.value
    }
}

// MARK: - Datestamp Window

@Suite("Datestamp Window")
struct DatestampWindowTests {
    let todaystamp = "2026-12-01"

    @Test(
        "Days from today through the window's last day are inside it",
        arguments: ["2026-12-01", "2026-12-05", "2026-12-10"]
    )
    func insideWindow(datestamp: String) {
        #expect(datestamp.isWithinNext(days: 10, todaystamp: todaystamp))
    }

    @Test(
        "Past days and days after the window are outside it",
        arguments: ["2026-11-30", "2026-12-11", "2027-01-01"]
    )
    func outsideWindow(datestamp: String) {
        #expect(!datestamp.isWithinNext(days: 10, todaystamp: todaystamp))
    }

    @Test("isNext7Days still ends after 6 days")
    func next7DaysBoundary() {
        #expect("2026-12-07".isNext7Days(todaystamp: todaystamp))
        #expect(!"2026-12-08".isNext7Days(todaystamp: todaystamp))
    }

    @Test("The window crosses month and year boundaries")
    func crossesYearBoundary() {
        #expect("2027-01-03".isWithinNext(days: 10, todaystamp: "2026-12-28"))
        #expect(!"2027-01-07".isWithinNext(days: 10, todaystamp: "2026-12-28"))
    }
}
