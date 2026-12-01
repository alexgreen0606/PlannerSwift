//
//  PlannerItemContext.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

struct PlannerItemContext {
    /// Planner-owned events, calendar events, and routine events, merged and sorted by sortDate.
    let sortedListItems: [PlannerItem]
    /// All-day and multi-day calendar events, read directly from EventKit and sorted by title.
    let sortedChipItems: [PlannerItem]
    /// Birthday calendar events, read directly from EventKit  and sorted by title.
    let sortedBirthdayItems: [PlannerBirthdayItem]
}
