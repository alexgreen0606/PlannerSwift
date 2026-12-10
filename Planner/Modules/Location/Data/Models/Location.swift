//
//  Location.swift
//  Planner
//
//  Created by Alex Green on 2/5/26.
//

import MapKit
import SwiftData
import SwiftDate
import SwiftUI

@Model
class Location {
    var name: String = ""
    var subtitle: String?
    var latitude: Double = 0.0
    var longitude: Double = 0.0
    var timeZoneIdentifier: String = ""

    /// Used for displaying recents in LocationSearchForm.
    var selectedOn: Date = Date.now

    // MARK: Sibling
    @Relationship(inverse: \Settings.homeLocation)
    var settings: Settings?

    // MARK: Sibling
    @Relationship(inverse: \Trip.location)
    var trips: [Trip]?

    // MARK: Sibling
    @Relationship(inverse: \Planner.location)
    var planners: [Planner]?

    // MARK: Sibling
    @Relationship(inverse: \PlannerEvent.location)
    var plannerEvents: [PlannerEvent]?

    // MARK: Sibling
    @Relationship(inverse: \RoutineEventPlannerState.location)
    var routineEventPlannerStates: [RoutineEventPlannerState]?

    init(
        name: String,
        subtitle: String? = nil,
        latitude: Double,
        longitude: Double,
        timeZoneIdentifier: String
    ) {
        self.name = name
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
        self.timeZoneIdentifier = timeZoneIdentifier
    }
}

// MARK: - Extension Helpers

extension Location {
    var safeTrips: [Trip] {
        trips ?? []
    }

    var safePlanners: [Planner] {
        planners ?? []
    }

    var safePlannerEvents: [PlannerEvent] {
        plannerEvents ?? []
    }

    var safeRoutineEventPlannerStates: [RoutineEventPlannerState] {
        routineEventPlannerStates ?? []
    }

    var coordinateId: String {
        CLLocationCoordinate2D(
            latitude: latitude,
            longitude: longitude
        ).id
    }

    var nameId: String {
        "\(name)-\(subtitle ?? "")"
    }

    var region: Region {
        let timeZone =
            TimeZone(identifier: timeZoneIdentifier)
                ?? {
                    assertionFailure(
                        "ERROR Location region: Could not create a TimeZone from identifier \(timeZoneIdentifier)"
                    )
                    return TimeZone.current
                }()

        return Region(
            calendar: Calendar.current,
            zone: timeZone,
            locale: Locale.current
        )
    }
}
