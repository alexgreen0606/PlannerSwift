//
//  EkEventPlannerState.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import Foundation
import SwiftData

@Model
final class EkEventPlannerState {
    #Index<EkEventPlannerState>([
        \.externalIdentifier, \.recurrenceOccurrenceDate,
    ])

    var externalIdentifier: String = ""
    var recurrenceOccurrenceDate: Date?

    /// Controlled by drag-and-drop. See `PlannerPositioned`.
    var sortDates: [String: Date] = [:]
    var isCompleted: Bool = false

    init(ekEvent: EKEvent) {
        self.externalIdentifier = ekEvent.calendarItemExternalIdentifier
        self.recurrenceOccurrenceDate = ekEvent.occurrenceDate
    }

    // MARK: - Legacy

    // Old approach: one position shared by every planner, replaced by `sortDates`. Never read or
    // write this in new code. It stays in the schema so existing CloudKit records still load and
    // `migrateLegacySortDates` can convert them. Remove along with that migration.

    var sortDate: Date = Date.now
}

// MARK: - Extension Helpers

extension EkEventPlannerState: PlannerPositioned {}
