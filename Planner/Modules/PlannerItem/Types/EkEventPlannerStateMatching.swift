//
//  EkEventPlannerStateMatching.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import SwiftData
import SwiftUI

/// How `EkEventPlannerStateLoaderView` queries the persisted states.
enum EkEventPlannerStateMatching {
    /// One exact (identifier, occurrence) predicate per event.
    /// Precise, but the predicate grows with the event count. Best for a single planner.
    case exactOccurrences
    /// Every state for the events' identifiers (any occurrence), matched to occurrences in memory.
    /// Keeps the predicate small for large ranges, such as a calendar month.
    case externalIdentifiers
}
