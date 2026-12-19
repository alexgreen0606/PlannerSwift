//
//  showCarriedOverToastIfMoved.swift
//  Planner
//
//  Created by Alex Green on 4/2/26.
//

import SwiftUI

/// Displays a toast when a flagged event was carried out of its planner.
@MainActor
func showCarriedOverToastIfMoved(
    /// The datestamps the event is now in.
    datestamps: Set<String>,
    sourceDatestamp: String,
    todaystamp: String,
    showToast: (Toast) -> Void,
    /// Slides the planner to a day (see `EnvironmentValues.showPlannerDay`).
    showPlannerDay: @escaping (String) -> Void
) {
    guard !datestamps.contains(sourceDatestamp),
        let datestamp = datestamps.first
    else { return }

    showToast(
        Toast(
            title:
                "Event carried to \(datestamp.countdown(todaystamp: todaystamp).lowercased())!",
            subtitle:
                "\(datestamp.dateWithYear) | \(datestamp.weekday)",
            iconConfig: IconConfig(
                name: "arrow.left.arrow.right",
                primaryColor: Color.label
            ),
            action: {
                showPlannerDay(datestamp)
            }
        )
    )
}
