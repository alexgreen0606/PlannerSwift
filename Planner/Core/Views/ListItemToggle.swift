//
//  ListItemToggle.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import SwiftUI

struct ListItemToggleView<Item: ListItem>: View {
    private let item: Item
    private let opacity: Double
    private let customToggleConfig: ToggleConfig?
    private let instantToggle: Bool

    /// - Parameter instantToggle: Skips the fade-out when the item is toggled.
    init(
        item: Item,
        color: Color? = nil,
        opacity: Double,
        customToggleConfig: ToggleConfig? = nil,
        instantToggle: Bool = false
    ) {
        self.item = item
        self.opacity = opacity
        self.customToggleConfig = customToggleConfig
        self.instantToggle = instantToggle

        customColor = color
    }

    private let customColor: Color?

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @Environment(ListEngine<Item>.self) private var listEngine

    @State private var isConfirmationOpen: Bool = false

    private var isChecked: Bool {
        if listEngine.isSelectMode {
            return listEngine.selectedItemIds.contains(item.id)
        }

        return listEngine.isItemToggled(item)
    }

    private var toggleConfig: ToggleConfig {
        if listEngine.isSelectMode {
            return selectionToggleConfig
        }

        if let customToggleConfig {
            return customToggleConfig
        }

        return ToggleConfig(
            completedIconConfig: IconConfig(
                name: "circle.inset.filled",
                primaryColor: color
            )
        )
    }

    /// The same symbols a native `List` shows while selecting: an empty circle, and a white
    /// checkmark on a filled circle of the tint.
    private var selectionToggleConfig: ToggleConfig {
        ToggleConfig(
            completedIconConfig: IconConfig(
                name: "checkmark.circle.fill",
                primaryColor: .white,
                secondaryColor: color
            )
        )
    }

    private var color: Color {
        guard let customColor else {
            return accentColor.swiftUiColor
        }

        return customColor
    }

    private var systemImageName: String {
        isChecked
            ? toggleConfig.completedIconConfig.name
            : toggleConfig.pendingIconConfig.name
    }

    private var primaryColor: Color {
        isChecked
            ? toggleConfig.completedIconConfig.primaryColor
            : toggleConfig.pendingIconConfig.primaryColor
    }

    private var secondaryColor: Color {
        isChecked
            ? toggleConfig.completedIconConfig.secondaryColor
            : toggleConfig.pendingIconConfig.secondaryColor
    }

    private var needsConfirmation: Bool {
        toggleConfig.confirmation != nil
    }

    // MARK: - Body

    var body: some View {
        Image(systemName: systemImageName)
            .imageScale(.large)
            // Note: Selecting uses the system's default replace, which draws the checkmark in.
            .contentTransition(
                .symbolEffect(
                    listEngine.isSelectMode ? .replace : .replace.downUp
                )
            )
            .foregroundStyle(
                primaryColor,
                secondaryColor
            )
            .opacity(opacity)
            .withConfirmation(
                toggleConfig.confirmation,
                isPresented: $isConfirmationOpen
            )
            .contentShape(Rectangle())
            .onTapGesture {
                customToggleConfig?.onClick?()

                if needsConfirmation {
                    isConfirmationOpen = true
                } else {
                    listEngine.toggleItem(item, instant: instantToggle)
                }
            }
    }
}
