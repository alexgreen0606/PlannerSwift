//
//  PlannerCoverContext.swift
//  Planner
//
//  Created by Alex Green on 5/17/26.
//

struct PlannerCoverContext: Identifiable, Equatable {
    let datestamp: String

    /// Today's planner, opened at launch (the "Today" homepage) rather than from a cell.
    let isLaunch: Bool

    init(datestamp: String, isLaunch: Bool = false) {
        self.datestamp = datestamp
        self.isLaunch = isLaunch
    }

    /// Also the zoom transition's source ID: every zoomable planner cell uses its datestamp.
    var id: String {
        datestamp
    }
}
