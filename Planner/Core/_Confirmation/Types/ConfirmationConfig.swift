//
//  ConfirmationConfig.swift
//  Planner
//
//  Created by Alex Green on 5/23/26.
//

import Foundation

struct ConfirmationConfig {
    let title: String
    let message: String
    let actions: [ConfirmationAction]
}

// MARK: - Extension Helpers

extension ConfirmationConfig {
    /// The title for deleting a single item.
    static func deleteSingleItemMessage(title: String, type: String, inForm: Bool) -> String {
        "Delete\(inForm ? " this" : "") \(type)\(inForm ? "" : " \"\(title)\"")?"
    }
}
