//
//  ChecklistItemHeader.swift
//  Planner
//
//  Created by Alex Green on 5/26/26.
//

import SwiftUI

struct ChecklistItemHeaderView: ToolbarContent {
    let item: ChecklistItem

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @EnvironmentObject private var listEngine: ListEngine<ChecklistItem>

    private var isRootFolder: Bool {
        item.parent == nil
    }

    private var width: CGFloat {
        if listEngine.isSelectMode {
            return item.type == .checklist ? 190 : 90
        }

        if isRootFolder || item.type == .checklist {
            return 270
        }

        return 210
    }

    // MARK: - Body

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            PageTitle(item.title)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: width, alignment: .leading)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
