//
//  Planner.swift
//  Planner
//
//  Created by Alex Green on 12/22/25.
//

import EventKit
import Fuse
import SwiftData
import SwiftDate
import SwiftUI

@Model
class Planner {

    /// Converts to the start of day (DateInRegion) based on the planner's time zone.
    var datestamp: String = ""

    /// Used to pick which copy survives deduplication. See `Deduplicatable`.
    var createdAt: Date = Date.distantPast

    var showCompleted: Bool = false

    /// When nil, it inherits from trip.
    /// If trip is nil, defaults to false.
    var excludeRoutine: Bool?

    // MARK: Sibling
    var location: Location?

    // MARK: Sibling
    var trip: Trip?

    init(datestamp: String, location: Location? = nil) {
        self.datestamp = datestamp
        self.location = location
        self.createdAt = Date()
    }

    // MARK: - Legacy

    // Old approach: per-weekday `Routine`s that copied their events into each planner.
    // Replaced by `RoutineEventSeries` and `RoutineEventPlannerState`. Never read or write these in new
    // code. They stay in the schema so existing CloudKit records still load and `migrateLegacyRoutines`
    // can convert them. Remove along with `_Deprecated/Routine_Original/`.

    // MARK: Sibling
    var routine: Routine?

    // MARK: Children
    @Relationship(
        deleteRule: .cascade,
        inverse: \RoutineEventRecordContext.planner
    )
    var routineEventRecordContexts: [RoutineEventRecordContext]?
}

extension Planner: nonisolated Deduplicatable {}

// MARK: - Extension Helpers

extension Planner {
    var safeExcludeRoutine: Bool {
        if let customExclusion = excludeRoutine {
            return customExclusion
        }
        return trip?.excludeRoutines ?? false
    }

    func startOfDay(settings: Settings) -> DateInRegion {
        datestamp.startOfDay(in: region(settings: settings))
    }

    // MARK: Location Variables

    func location(settings: Settings)
        /// nil means the device location is used and hasn't loaded yet.
        -> Location?
    {
        location
            ?? trip?.location
            ?? settings.homeLocation
    }

    func region(settings: Settings) -> Region {
        location?.region ?? trip?.location?.region ?? settings.homeRegion
    }

    /// Takes the home region as a value, so it can run off the main actor (ex: `SearchService`)
    /// without reading the main context's `Settings`.
    func region(homeRegion: Region) -> Region {
        location?.region ?? trip?.location?.region ?? homeRegion
    }

    func startOfDay(homeRegion: Region) -> DateInRegion {
        datestamp.startOfDay(in: region(homeRegion: homeRegion))
    }

    func locationLabel(settings: Settings)
        -> String
    {
        location(settings: settings)?.name
            ?? "Current Location"
    }

    func locationIconConfig(settings: Settings, accentColor: AccentColor)
        -> IconConfig
    {
        if location != nil {
            return IconConfig(
                name: "mappin.and.ellipse",
                primaryColor: accentColor.swiftUiColor
            )
        }

        if trip != nil {
            return IconConfig(
                name: "suitcase"
            )
        }

        return settings.homeLocationIconConfig
    }

    // MARK: Legacy

    /// Old approach. See the legacy section on `Planner`.
    var safeRoutineEventRecordContexts: [RoutineEventRecordContext] {
        routineEventRecordContexts ?? []
    }
}
