//
//  RoutineEventItemsLoader.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import SwiftData
import SwiftUI

/// Loads a weekday's routine as of today, sorted by position.
struct RoutineEventItemsLoaderView<Content: View>: View {
    private let weekday: Weekday
    private let todaystamp: String
    private let content: ([RoutineEventItem]) -> Content

    init(
        weekday: Weekday,
        todaystamp: String,
        @ViewBuilder content: @escaping ([RoutineEventItem]) -> Content
    ) {
        self.weekday = weekday
        self.todaystamp = todaystamp
        self.content = content

        _sortedPlacements = Query(
            filter: RoutineEventPlacement.placements(for: weekday),
            sort: \.sortDate
        )
    }

    @Query private var sortedPlacements: [RoutineEventPlacement]

    // MARK: - Body

    var body: some View {
        content(
            sortedPlacements.routineEventItems(
                for: weekday,
                todaystamp: todaystamp
            )
        )
    }
}
