//
//  ModelContext+LegacySortDateMigration.swift
//  Planner
//
//  Created by Alex Green on 12/2/26.
//

import Foundation
import SwiftData

extension ModelContext {
    /// Converts the legacy `sortDate` of every planner event and calendar event state (one position
    /// shared by every planner) into `sortDates` (a position per planner, see `PlannerPositioned`).
    ///
    /// A legacy sort date always fell within the day of the planner it was generated for. Untimed
    /// items appear in one planner, so the position is keyed by it. Timed items are keyed by every
    /// planner day the sort date could fall in (planners have their own time zones), which keeps the
    /// legacy behavior of sharing one position across the item's planners.
    ///
    /// Must run before any planner loads, or the planners would place the unmigrated items at their
    /// top. Runs once per device. Records synced in afterward from a device still running an older
    /// build have no positions, so they're placed at the top of their planners.
    ///
    /// Remove along with the legacy `sortDate` properties once every device has migrated.
    @MainActor
    func migrateLegacySortDates(userDefaults: UserDefaults = .standard) {
        guard
            !userDefaults.bool(forKey: LegacySortDateMigration.DID_MIGRATE_KEY)
        else { return }

        do {
            for plannerEvent in try fetch(FetchDescriptor<PlannerEvent>())
            where plannerEvent.sortDates.isEmpty {
                plannerEvent.sortDates = legacySortDates(
                    plannerEvent.sortDate,
                    untimedDatestamp: plannerEvent.time == nil
                        ? plannerEvent.datestamp : nil
                )
            }

            for state in try fetch(FetchDescriptor<EkEventPlannerState>())
            where state.sortDates.isEmpty {
                state.sortDates = legacySortDates(
                    state.sortDate,
                    untimedDatestamp: nil
                )
            }
        } catch {
            assertionFailure(
                "ERROR ModelContext+LegacySortDateMigration migrateLegacySortDates: \(error)"
            )
            return
        }

        safeSave("ModelContext+LegacySortDateMigration migrateLegacySortDates")

        userDefaults.set(true, forKey: LegacySortDateMigration.DID_MIGRATE_KEY)
    }
}

// MARK: - Helpers

private enum LegacySortDateMigration {
    static let DID_MIGRATE_KEY = "didMigrateLegacySortDates"
}

/// Keys a legacy sort date by the planners it applies to.
private func legacySortDates(
    _ legacySortDate: Date,
    /// The only planner the item appears in. Nil when the item may appear in several planners.
    untimedDatestamp: String?
) -> [String: Date] {
    let datestamps =
        untimedDatestamp.map { [$0] }
        ?? getSortedPossibleDatestamps(for: legacySortDate)

    return Dictionary(
        datestamps.map { ($0, legacySortDate) },
        uniquingKeysWith: { first, _ in first }
    )
}
