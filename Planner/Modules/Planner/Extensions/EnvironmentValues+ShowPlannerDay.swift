//
//  EnvironmentValues+ShowPlannerDay.swift
//  Planner
//
//  Created by Alex Green on 12/18/26.
//

import SwiftUI

extension EnvironmentValues {
    /// Slides the open planner to a day (ex: from a toast about an event that moved there).
    /// Set by `PlannerRootView`. Does nothing outside a planner.
    @Entry var showPlannerDay: (String) -> Void = { _ in }
}
