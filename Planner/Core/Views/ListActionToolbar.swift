//
//  ListActionToolbar.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import SwiftUI

struct ListActionToolbarView<Item: ListItem, SelectedItemActions: View>: View {
    private let keyboardAccessory: ListKeyboardAccessoryView?
    private let selectedItemActions: SelectedItemActions
    private let leadingAccessory: AnyView?
    private let createItem: () -> Void

    init(
        accentColor: Color? = nil,
        keyboardAccessory: ListKeyboardAccessoryView? = nil,
        /// Shown at the bottom leading edge while no item is being edited.
        leadingAccessory: AnyView? = nil,
        selectedItemActions: SelectedItemActions,
        createItem: @escaping () -> Void
    ) {
        self.selectedItemActions = selectedItemActions
        self.keyboardAccessory = keyboardAccessory
        self.leadingAccessory = leadingAccessory
        self.createItem = createItem

        customAccentColor = accentColor
    }

    private let customAccentColor: Color?

    @Environment(ListEngine<Item>.self) private var listEngine

    private var padding: EdgeInsets {
        if listEngine.isFocused {
            return EdgeInsets(
                top: 16,
                leading: 16,
                bottom: 8,
                trailing: 16
            )
        }

        return EdgeInsets(
            top: 0,
            leading: 16,
            bottom: -8,
            trailing: 16
        )
    }

    // MARK: - Body

    var body: some View {
        Group {
            if !listEngine.isSelectMode {
                HStack(alignment: .bottom) {
                    if listEngine.isFocused {
                        keyboardAccessory
                    } else if let leadingAccessory {
                        leadingAccessory
                    }

                    Spacer()

                    ProminentListButtonView<Item>(
                        color: customAccentColor,
                        createItem: createItem
                    )
                }
                .frame(maxWidth: .infinity)
            } else {
                selectedItemActions
            }
        }
        .padding(padding)
    }
}
