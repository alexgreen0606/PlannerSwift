//
//  PlannerWeatherLoader.swift
//  Planner
//
//  Created by Alex Green on 7/20/26.
//

import SwiftData
import SwiftDate
import SwiftUI

/// Reads a planner's stored weather.
/// Read-only: `PlannerWeatherPrefetcherView` keeps the forecast window stored, so showing weather never fetches.
struct PlannerWeatherLoaderView<Content: View>: View {
    let planner: Planner
    let settings: Settings
    @ViewBuilder let content: (PlannerWeather?) -> Content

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
