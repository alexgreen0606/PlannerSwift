//
//  PlannerWeatherLoader.swift
//  Planner
//
//  Created by Alex Green on 7/20/26.
//

import SwiftData
import SwiftDate
import SwiftUI

struct PlannerWeatherLoaderView<Content: View>: View {
    let planner: Planner
    let settings: Settings
    @ViewBuilder let content: (PlannerWeather?) -> Content

    @EnvironmentObject private var weatherService: PlannerWeatherService
    @EnvironmentObject private var todayService: TodayService

    /// nil means the device location is used and hasn't loaded yet.
    private var location: Location? {
        planner.location(settings: settings)
    }

    // MARK: - Body

    var body: some View {
        let startOfDay = planner.startOfDay(settings: settings)

        PlannerWeatherQueryView(
            coordinateId: location.coordinateId,
            startOfDay: startOfDay.date,
            content: content
        )

        // MARK: Sync weather on appear, location change, date change, or refresh.

        .task(
            id: syncId(
                coordinateId: location.coordinateId,
                startOfDay: startOfDay.date
            )
        ) {
            guard let location else { return }

            weatherService.syncIfNeeded(
                location: location,
                startOfDay: startOfDay,
                datestamp: planner.datestamp,
                todaystamp: todayService.todaystamp
            )
        }
    }

    private func syncId(coordinateId: String, startOfDay: Date) -> String {
        "\(coordinateId)_\(startOfDay.timeIntervalSince1970)_\(todayService.todaystamp)_\(weatherService.refreshToken)"
    }
}

// MARK: - Helper View

private struct PlannerWeatherQueryView<Content: View>: View {
    @ViewBuilder private let content: (PlannerWeather?) -> Content

    init(
        coordinateId: String,
        startOfDay: Date,
        @ViewBuilder content: @escaping (PlannerWeather?) -> Content
    ) {
        self.content = content

        _forecasts = Query(
            filter: PlannerWeather.plannerWeather(
                for: startOfDay,
                coordinateId: coordinateId
            )
        )
    }

    @Query private var forecasts: [PlannerWeather]

    // MARK: - Body

    var body: some View {
        content(forecasts.first)
    }
}
