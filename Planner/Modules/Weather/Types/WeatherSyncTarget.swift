//
//  WeatherSyncTarget.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import Foundation
import SwiftDate

/// One day whose weather should stay stored, at the location that day's planner resolves to.
struct WeatherSyncTarget {
    let location: Location
    let startOfDay: DateInRegion
    let datestamp: String
}

// MARK: - Extension Helpers

extension WeatherSyncTarget {
    /// Identifies the stored weather this target needs. Changes when the day's location or date changes.
    var locationDateId: String {
        getLocationDateId(
            coordinateId: location.coordinateId,
            startOfDay: startOfDay.date
        )
    }

    /// Builds a target for each datestamp, using its planner when one is stored and the home
    /// location otherwise.
    /// Days without a location (the device location is used and hasn't loaded) are skipped.
    static func targets(
        for datestamps: [String],
        planners: [Planner],
        settings: Settings
    ) -> [WeatherSyncTarget] {
        let plannersByDatestamp = Dictionary(
            planners.map { ($0.datestamp, $0) },
            // Note: Duplicates merge to the same day, so either copy resolves the same location.
            uniquingKeysWith: { first, _ in first }
        )

        return datestamps.compactMap { datestamp in
            let planner = plannersByDatestamp[datestamp]

            guard
                let location = planner?.location(settings: settings)
                    ?? settings.homeLocation
            else { return nil }

            let region = planner?.region(settings: settings) ?? settings.homeRegion

            return WeatherSyncTarget(
                location: location,
                startOfDay: datestamp.startOfDay(in: region),
                datestamp: datestamp
            )
        }
    }
}
