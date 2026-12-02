//
//  ModelContext+PlannerWeather.swift
//  Planner
//
//  Created by Alex Green on 7/17/26.
//

import Foundation
import SwiftData
import SwiftDate

extension ModelContext {
    // MARK: - CREATE

    private func createPlannerWeather(
        for forecast: DailyForecast,
        at coordinateId: String,
        on startOfDay: Date
    ) {
        insert(
            PlannerWeather(
                coordinateId: coordinateId,
                startOfDay: startOfDay,
                forecast: forecast
            )
        )

        // Note: Don't save the context here. It is part of a larger pipeline.
    }

    // MARK: - READ

    func getPlannerWeather(
        for startOfDay: Date,
        at coordinateId: String
    )
        -> PlannerWeather?
    {
        do {
            return try fetch(
                FetchDescriptor<PlannerWeather>(
                    predicate: PlannerWeather.plannerWeather(
                        for: startOfDay,
                        coordinateId: coordinateId
                    ),
                    sortBy: [
                        SortDescriptor(
                            \PlannerWeather.fetchedAt,
                            order: .reverse
                        )
                    ]
                )
            ).first
        } catch {
            assertionFailure(
                "ERROR ModelContext+PlannerWeather getPlannerWeather: \(error)"
            )
        }

        return nil
    }

    // MARK: - Synchronization

    /// Upserts a weather record for each day of the forecast.
    func savePlannerWeather(
        _ forecasts: [DailyForecast],
        at coordinateId: String,
        in region: Region
    ) {
        for forecast in forecasts {
            let startOfDay = DateInRegion(forecast.date, region: region)
                .dateAtStartOf(.day)
                .date

            if let existing = getPlannerWeather(
                for: startOfDay,
                at: coordinateId
            ) {
                existing.sync(with: forecast)
            } else {
                createPlannerWeather(
                    for: forecast,
                    at: coordinateId,
                    on: startOfDay
                )
            }
        }

        safeSave("ModelContext+PlannerWeather savePlannerWeather")
    }
}
