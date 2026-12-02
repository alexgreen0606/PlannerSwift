//
//  DailyForecast.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import CoreLocation
import Foundation
import WeatherKit

/// One day of forecast data, decoupled from WeatherKit so it can be built in tests.
nonisolated struct DailyForecast: Sendable, Equatable {
    /// The start of the day in the forecast location's time zone.
    let date: Date
    let symbolName: String
    let condition: String

    /// Stored in Farenheit.
    let highTemp: Double
    let lowTemp: Double
}

nonisolated extension DailyForecast {
    init(dayWeather: DayWeather) {
        self.init(
            date: dayWeather.date,
            symbolName: dayWeather.symbolName,
            condition: dayWeather.condition.description,
            highTemp: dayWeather.highTemperature.converted(to: .fahrenheit).value,
            lowTemp: dayWeather.lowTemperature.converted(to: .fahrenheit).value
        )
    }
}

// MARK: - Provider

/// Fetches the daily forecast for a location.
nonisolated protocol DailyForecastProvider: Sendable {
    func dailyForecast(for location: CLLocation) async throws -> [DailyForecast]
}

/// The live provider, backed by WeatherKit.
nonisolated struct WeatherKitForecastProvider: DailyForecastProvider {
    func dailyForecast(for location: CLLocation) async throws -> [DailyForecast] {
        try await WeatherService.shared
            .weather(for: location, including: .daily)
            .map(DailyForecast.init(dayWeather:))
    }
}
