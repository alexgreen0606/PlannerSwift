//
//  PlannerLoader.swift
//  Planner
//
//  Created by Alex Green on 5/13/26.
//

import Combine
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

        // Note: Never inserted into the model context, so it's never saved. Built once per view
        // (the autoclosure), since this init runs on every parent update.
        _placeholder = StateObject(
            wrappedValue: PlaceholderHolder(
                planner: usesPlaceholder ? Planner(datestamp: datestamp) : nil
            )
        )

        _planners = Query(
            filter: Planner.planners(datestamp: datestamp)
        )
    }

    @Environment(\.modelContext) private var modelContext

    @Query private var planners: [Planner]

    @StateObject private var placeholder: PlaceholderHolder

    /// The same planner deduplication keeps, so merging never swaps the planner on screen.
    private var planner: Planner? {
        planners.survivor
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            // Note: One branch, so the content keeps its state when a stored planner replaces the
            // placeholder (ex: the first edit to a day creates its planner).
            if let shown = planner ?? (usesPlaceholder ? placeholder.planner : nil) {
                content(shown)
            }
        }
        .deduplicating(count: planners.count) {
            modelContext.deduplicatePlanners(for: datestamp)
        }
    }
}

// MARK: - Placeholder Holder

private final class PlaceholderHolder: ObservableObject {
    let planner: Planner?

    init(planner: Planner?) {
        self.planner = planner
    }
}
