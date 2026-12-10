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
    private let usesPlaceholder: Bool
    private let content: (Planner) -> Content

    init(
        datestamp: String,
        /// When no planner is stored for the day, shows an unsaved stand-in instead of nothing.
        /// For read-only views: the stand-in has no location or trip, so it follows the home location.
        usesPlaceholder: Bool = false,
        @ViewBuilder content: @escaping (Planner) -> Content
    ) {
        self.datestamp = datestamp
        self.usesPlaceholder = usesPlaceholder
        self.content = content

        // Note: Never inserted into the model context, so it's never saved.
        _placeholder = State(
            initialValue: usesPlaceholder ? Planner(datestamp: datestamp) : nil
        )

        _planners = Query(
            filter: Planner.planners(datestamp: datestamp)
        )
    }

    @Environment(\.modelContext) private var modelContext

    @Query private var planners: [Planner]

    @State private var placeholder: Planner?

    /// The same planner deduplication keeps, so merging never swaps the planner on screen.
    private var planner: Planner? {
        planners.survivor
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            if let planner {
                content(planner)
            } else if usesPlaceholder, let placeholder {
                content(placeholder)
            }
        }
        .deduplicating(count: planners.count) {
            modelContext.deduplicatePlanners(for: datestamp)
        }
    }
}
