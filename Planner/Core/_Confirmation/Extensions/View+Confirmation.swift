//
//  View+Confirmation.swift
//  Planner
//
//  Created by Alex Green on 2/12/26.
//

import SwiftUI

extension View {
    func withConfirmation(
        _ config: ConfirmationConfig?,
        isPresented: Binding<Bool>
    ) -> some View {
        modifier(
            ConfirmationModifier(
                isPresented: isPresented,
                config: config
            )
        )
    }
}

// MARK: - Modifier

private struct ConfirmationModifier: ViewModifier {
    @Binding var isPresented: Bool
    let config: ConfirmationConfig?

    // MARK: - Body

    func body(content: Content) -> some View {
        if let config {
            content
                .confirmationDialog(
                    config.title,
                    isPresented: $isPresented,
                    titleVisibility: .visible
                ) {
                    ForEach(config.actions) { action in
                        Button(
                            action.title,
                            role: action.role,
                            action: action.handler
                        )
                    }
                } message: {
                    Text(config.message)
                }
        } else {
            content
        }
    }
}
