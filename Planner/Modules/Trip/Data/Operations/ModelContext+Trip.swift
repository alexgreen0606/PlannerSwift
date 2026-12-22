//
//  ModelContext+Trip.swift
//  Planner
//
//  Created by Alex Green on 3/23/26.
//

import Foundation
import SwiftData

extension ModelContext {
    // MARK: - READ

    @MainActor
    func getExistingTripDatestamps() -> Set<String> {
        do {
            let existingTrips = try fetch(
                FetchDescriptor<Trip>()
            )

            return Set(
                existingTrips
                    .flatMap(\.safePlanners)
                    .map(\.datestamp)
            )
        } catch {
            assertionFailure(
                "ERROR ModelContext+Trip getExistingTripDatestamps: \(error)"
            )
        }

        return []
    }

    // MARK: - UPDATE

    @MainActor
    @discardableResult
    func updateTrip(
        _ sourceTrip: Trip?,
        with draftTrip: DraftTrip,
        plannerListService: PlannerListService
    ) -> Trip {
        let trip = sourceTrip ?? Trip()

        trip.title = draftTrip.title.trimmed
        trip.location = draftTrip.location
        trip.excludeRoutines = draftTrip.excludeRoutines

        // Note: A synced duplicate planner can share a day with another in the trip until the
        // duplicates merge. Keeps the copy deduplication keeps.
        let existingPlanners = Dictionary(
            trip.safePlanners.map { ($0.datestamp, $0) },
            uniquingKeysWith: { first, second in [first, second].survivor ?? first }
        )

        let existingDatestamps = Set(existingPlanners.keys)
        let newDatestamps = Set(draftTrip.datestamps)

        let datestampsToAdd = newDatestamps.subtracting(existingDatestamps)
        let datestampsToRemove = existingDatestamps.subtracting(newDatestamps)

        // Add new planners to the trip.
        for datestamp in datestampsToAdd {
            let planner = getPlanner(for: datestamp)
            trip.planners.safeAppend(planner)
            planner.trip = trip
        }

        // Remove stale planners from the trip.
        for datestamp in datestampsToRemove {
            guard let planner = existingPlanners[datestamp] else { continue }

            trip.planners?.removeAll { $0 === planner }
            planner.trip = nil
        }

        let sortedPlanners = trip.sortedPlanners

        trip.firstDatestamp = sortedPlanners.first?.datestamp ?? ""
        trip.lastDatestamp = sortedPlanners.last?.datestamp ?? ""

        insertIfNeeded(trip)
        safeSave("ModelContext+Trip updateTrip")

        // Re-search in case routine changes now match the search query.
        if plannerListService.activeQuery != nil {
            plannerListService.loadPlannerList()
        }

        return trip
    }
}
