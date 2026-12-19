//
//  SelectItemsButton.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import SwiftUI

struct SelectItemsButtonView<Item: ListItem>: View {
    private let itemsLabel: String
    private let hasVisibleItem: Bool

    init(itemsLabel: String = "Items", hasVisibleItem: Bool) {
        self.itemsLabel = itemsLabel
        self.hasVisibleItem = hasVisibleItem
    }

    @Environment(ListEngine<Item>.self) private var listEngine

    // MARK: - Body

    var body: some View {
        Button {
            listEngine.toggleSelectMode()
        } label: {
            Label(
                "Select \(itemsLabel)",
                systemImage: "checklist"
            )
        }
        .disabled(!hasVisibleItem)
    }
}
