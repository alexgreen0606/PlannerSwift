//
//  RoutineEventContext.swift
//  Planner
//
//  Created by Alex Green on 4/5/26.
//

import Foundation
import SwiftData

@Model
final class RoutineEventContext {

    var stableId: UUID = UUID()

    var title: String = ""
    var notes: String = ""
    var time: Date?

    var version: Double = 1.0

    // MARK: Children
    @Relationship(
        deleteRule: .cascade,
        inverse: \RoutineEvent.routineEventContext
    )
    var routineEvents: [RoutineEvent]?

    init() {}
}

// MARK: - Extension Helpers

extension RoutineEventContext {
    var safeRoutineEvents: [RoutineEvent] {
        routineEvents ?? []
    }
}
