//
//  ChecklistItemHeader.swift
//  Planner
//
//  Created by Alex Green on 5/26/26.
//

import SwiftUI

struct ChecklistItemHeaderView: ToolbarContent {
    let item: ChecklistItem

    // MARK: - Body

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            PageTitle(item.title)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
