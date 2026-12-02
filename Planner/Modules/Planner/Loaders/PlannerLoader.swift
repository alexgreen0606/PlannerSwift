//
//  PlannerLoader.swift
//  Planner
//
//  Created by Alex Green on 5/13/26.
//

import SwiftData
import SwiftDate
import SwiftUI

struct PlannerLoaderView<Content: View>: View {
    private let datestamp: String
    private let content: (Planner) -> Content

    init(
        datestamp: String,
        @ViewBuilder content: @escaping (Planner) -> Content
    ) {
        self.datestamp = datestamp
        self.content = content

        _planners = Query(
            filter: Planner.planners(datestamp: datestamp)
        )
    }


    @Environment(\.modelContext) private var modelContext

    @Query private var planners: [Planner]

    /// The same planner deduplication keeps, so merging never swaps the planner on screen.
    private var planner: Planner? {
        planners.survivor
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            if let planner {
                content(planner)
            }
        }
        .deduplicating(count: planners.count) {
            modelContext.deduplicatePlanners(for: datestamp)
        }
    }
}
