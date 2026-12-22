//
//  ToggleConfig.swift
//  Planner
//
//  Created by Alex Green on 5/23/26.
//

struct ToggleConfig {
    let pendingIconConfig: IconConfig
    let completedIconConfig: IconConfig
    let confirmation: ConfirmationConfig?
    let onClick: (() -> Void)?

    init(
        pendingIconConfig: IconConfig = IconConfig(name: "circle"),
        /// Defaults to `pendingIconConfig`, for toggles that are never completed.
        completedIconConfig: IconConfig? = nil,
        confirmation: ConfirmationConfig? = nil,
        onClick: (() -> Void)? = nil
    ) {
        self.pendingIconConfig = pendingIconConfig
        self.completedIconConfig = completedIconConfig ?? pendingIconConfig
        self.confirmation = confirmation
        self.onClick = onClick
    }
}
