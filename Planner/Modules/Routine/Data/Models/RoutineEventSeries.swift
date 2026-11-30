//
//  RoutineEventSeries.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftData

/// The stable identity of a recurring routine event.
///
/// The series holds no content of its own. What the event says and which weekdays it appears on
/// are versioned by date (`RoutineEventVersion`), so any day's routine can be reconstructed as it
/// was. Its position within each weekday's routine (`RoutineEventPlacement`) is not versioned.
@Model
final class RoutineEventSeries {

    var stableId: UUID = UUID()

    // MARK: Children
    @Relationship(
        deleteRule: .cascade,
        inverse: \RoutineEventVersion.series
    )
    var versions: [RoutineEventVersion]?

    // MARK: Children
    @Relationship(
        deleteRule: .cascade,
        inverse: \RoutineEventPlacement.series
    )
    var placements: [RoutineEventPlacement]?

    // MARK: Children
    /// Note: Not cascade-deleted, so completed history survives the series.
    @Relationship(inverse: \RoutineEventPlannerState.series)
    var plannerStates: [RoutineEventPlannerState]?

    init() {}
}
