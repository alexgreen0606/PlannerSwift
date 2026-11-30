//
//  RoutineEventPlannerState+.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftDate

extension RoutineEventPlannerState {
    /// True when the generated occurrence should not be shown.
    /// Converted occurrences are shown through their calendar event instead.
    var hidesOccurrence: Bool {
        isRemoved || ekEventExternalIdentifier != nil
    }

    // MARK: - Resolved Content

    func resolvedTitle(from version: RoutineEventVersion) -> String {
        isCustomized ? title : version.title
    }

    func resolvedNotes(from version: RoutineEventVersion) -> String {
        isCustomized ? notes : version.notes
    }

    func resolvedTime(
        from version: RoutineEventVersion,
        originStartOfDay: DateInRegion
    ) -> Date? {
        isCustomized ? time : version.date(on: originStartOfDay)
    }

    /// The day of an untimed occurrence. Nil when the occurrence is timed.
    func resolvedDatestamp(
        from version: RoutineEventVersion,
        originStartOfDay: DateInRegion
    ) -> String? {
        guard
            resolvedTime(from: version, originStartOfDay: originStartOfDay)
                == nil
        else {
            return nil
        }

        return isCustomized
            ? (datestamp ?? originDatestamp) : originDatestamp
    }

    // MARK: - Customization

    /// Copies the series content into the state so the occurrence stops syncing with its series.
    /// Call before applying an edit, and on completion. Does nothing if already customized.
    func customize(
        from version: RoutineEventVersion,
        originStartOfDay: DateInRegion
    ) {
        guard !isCustomized else { return }

        isCustomized = true

        title = version.title
        notes = version.notes
        time = version.date(on: originStartOfDay)
        datestamp = time == nil ? originDatestamp : nil
    }

    /// Returns the occurrence to its series' content. Keeps position, completion, and flag state.
    func revertToRoutine() {
        isCustomized = false

        title = ""
        notes = ""
        time = nil
        datestamp = nil
        location = nil
    }
}
