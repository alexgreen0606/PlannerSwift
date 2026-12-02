//
//  PlannerSearchToolbar.swift
//  Planner
//
//  Created by Alex Green on 11/27/26.
//

import SwiftUI

struct PlannerSearchToolbarView: ToolbarContent {
    var isSearchFocused: FocusState<Bool>.Binding
    let settings: Settings

    @EnvironmentObject private var plannerListService: PlannerListService

    private var activeQuery: PlannerSearchQuery? {
        plannerListService.activeQuery
    }

    // MARK: - Body

    var body: some ToolbarContent {
        PlannerFilterToolbarView(
            draftQuery: $plannerListService.draftQuery,
            filterCount: activeQuery?.filterCount,
            settings: settings
        )

        ToolbarItem(placement: .topBarLeading) {
            Button("", systemImage: "magnifyingglass") {
                isSearchFocused.wrappedValue.toggle()
            }
            .badge(
                activeQuery?.isSearchingText == true ? "1" : nil
            )
        }
        
        ToolbarSpacer(.fixed, placement: .topBarLeading)

        if activeQuery?.filterCount != nil
            || activeQuery?.isSearchingText == true
        {
            ToolbarItem(placement: .topBarLeading) {
                Button("Reset") {
                    plannerListService.draftQuery = PlannerSearchQuery(
                        text: "",
                        calendarIds: []
                    )

                    withAnimation {
                        plannerListService.loadPlannerList()
                    }
                }
            }
        }
    }
}
