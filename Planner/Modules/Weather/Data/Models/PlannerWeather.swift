//
//  PlannerWeather.swift
//  Planner
//
//  Created by Alex Green on 7/17/26.
//

import Foundation
import SwiftData
import SwiftDate
import SwiftUI

@Model
class PlannerWeather {

    var coordinateId: String = ""
    var startOfDay: Date = Date.now

    /// Combines coordinateId and startOfDay to make a unique identifier.
    var locationDateId: String = ""

    var symbolName: String = ""
    var condition: String = ""

    /// Stored in Farenheit.
    var highTemp: Double = 0.0
    var lowTemp: Double = 0.0

    var fetchedAt: Date = Date.now

    init(coordinateId: String, startOfDay: Date, forecast: DailyForecast) {

        self.coordinateId = coordinateId
        self.startOfDay = startOfDay

        self.locationDateId = getLocationDateId(
            coordinateId: coordinateId,
            startOfDay: startOfDay
        )

        self.symbolName = forecast.symbolName
        self.condition = forecast.condition
        self.highTemp = forecast.highTemp
        self.lowTemp = forecast.lowTemp
    }
}

// MARK: - Extension Helpers

extension PlannerWeather {
    func sync(with forecast: DailyForecast) {
        symbolName = forecast.symbolName
        condition = forecast.condition
        highTemp = forecast.highTemp
        lowTemp = forecast.lowTemp
        fetchedAt = Date.now
    }
}
