//
//  PlannerContextLoader.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import SwiftUI

struct PlannerContextLoaderView<Content: View>: View {
    let datestamp: String
    /// See `PlannerLoaderView`.
    var usesPlaceholder = false
    /// See `PlannerItemContextLoaderView`.
    var loadsImmediately = false
    let settings: Settings
    let content: (PlannerContext) -> Content

    @EnvironmentObject private var calendarService: CalendarService

    // MARK: - Body

    var body: some View {
        PlannerLoaderView(
            datestamp: datestamp,
            usesPlaceholder: usesPlaceholder
        ) { planner in
            PlannerItemContextLoaderView(
                planner: planner,
                calendarService: calendarService,
                settings: settings,
                loadsImmediately: loadsImmediately
            ) { itemContext in
                content(
                    PlannerContext(
                        planner: planner,
                        itemContext: itemContext
                    )
                )
            }
        }
    }
}
