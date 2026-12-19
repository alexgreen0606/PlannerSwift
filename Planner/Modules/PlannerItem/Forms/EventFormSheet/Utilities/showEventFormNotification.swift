//
//  showEventFormNotification.swift
//  Planner
//
//  Created by Alex Green on 11/23/26.
//

import SwiftUI

/// Shows a toast when a saved event left the planner it was edited in. Tapping it slides the
/// planner to the event's new day.
@MainActor
func showEventFormNotification(
    destinationDatestamps: Set<String>,
    sourceDatestamp: String,
    todayService: TodayService,
    showToast: (Toast) -> Void,
    /// Slides the planner to a day (see `EnvironmentValues.showPlannerDay`).
    showPlannerDay: @escaping (String) -> Void
) {
    let cutoffDatestamp = todayService.minStartOfDay.datestamp

    guard !destinationDatestamps.contains(sourceDatestamp),
        let earliestDatestamp =
            destinationDatestamps
            .filter({ $0 >= cutoffDatestamp })
            .sorted()
            .first
    else {
        return
    }

    let leftArrowColor =
        earliestDatestamp > sourceDatestamp
        ? Color.secondary : Color.label
    let rightArrowColor =
        earliestDatestamp > sourceDatestamp
        ? Color.label : Color.secondary

    showToast(
        Toast(
            title: "Successfully moved event!",
            subtitle:
                "\(earliestDatestamp.dateWithYear) | \(earliestDatestamp.weekday)",
            iconConfig: IconConfig(
                name: "arrow.left.arrow.right",
                primaryColor: leftArrowColor,
                secondaryColor: rightArrowColor
            ),
            action: {
                showPlannerDay(earliestDatestamp)
            }
        )
    )
}
