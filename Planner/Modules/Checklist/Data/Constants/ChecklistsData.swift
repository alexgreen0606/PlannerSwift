//
//  ChecklistsData.swift
//  Planner
//
//  Created by Alex Green on 5/28/26.
//

enum ChecklistsData {
    nonisolated static let SORT_INDEX_SPACING: Double = 512.0
    static let SORT_KEY_SPACE = SortKeySpace.unbounded(
        from: 0,
        spacing: SORT_INDEX_SPACING
    )
}
