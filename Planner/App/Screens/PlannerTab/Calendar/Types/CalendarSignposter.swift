//
//  CalendarSignposter.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import Foundation
import os

/// Signposts for profiling the calendar's loading and layout.
enum CalendarSignposter {
    nonisolated static let shared = OSSignposter(
        subsystem: Bundle.main.bundleIdentifier ?? "Planner",
        category: "Calendar"
    )
}
