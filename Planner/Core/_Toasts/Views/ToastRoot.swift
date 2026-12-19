//
//  ToastRoot.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import SwiftUI

@MainActor
struct ToastRootView<Content: View>: View {
    private let isKeyboardFocused: Bool
    private let blurFocusedItem: () -> Void
    private var content: Content

    // MARK: Tab Page (Dashboard)
    init(
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isKeyboardFocused = false
        self.blurFocusedItem = {}
        self.content = content()
    }

    // MARK: List Page (Planner, Checklist, Routine)
    init<Item: ListItem>(
        listEngine: ListEngine<Item>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isKeyboardFocused = listEngine.isFocused
        self.blurFocusedItem = listEngine.blur
        self.content = content()
    }

    private let animation: Animation = .interpolatingSpring(
        duration: 0.35,
        bounce: 0,
        initialVelocity: 0
    )

    @State private var activeToast: Toast? = nil

    @State private var toastDismissWorkItem: DispatchWorkItem?

    @State private var showToastAction = ShowToastAction()

    private var keyboardPadding: CGFloat {
        isKeyboardFocused ? 16 : 0
    }

    // MARK: - Body

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if let activeToast {
                    ToastView(
                        toast: activeToast,
                        blurFocusedItem: blurFocusedItem,
                        dismiss: dismiss
                    )
                    .padding(.bottom, keyboardPadding)
                }
            }
            // Note: The same closure every time. A new one would count as a changed environment value
            // and update every view reading it, each time this root re-renders (ex: every day turned
            // in the planner).
            .environment(\.showToast, stableShowToast)
    }

    // MARK: - Functions

    private var stableShowToast: (Toast) -> Void {
        if let action = showToastAction.action {
            return action
        }

        // Note: Captures a copy of this view, which is fine: its state lives outside the copy.
        let action: (Toast) -> Void = { toast in
            show(toast)
        }

        showToastAction.action = action
        return action
    }

    private func show(_ toast: Toast) {
        withAnimation(
            animation.logicallyComplete(after: 0.2),
            completionCriteria: .logicallyComplete
        ) {
            if activeToast != nil {
                activeToast = nil
            }
        } completion: {
            toastDismissWorkItem?.cancel()

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(animation) {
                    activeToast = toast
                }
            }

            toastDismissWorkItem = .init(block: dismiss)

            if let toastDismissWorkItem {
                DispatchQueue.main.asyncAfter(
                    deadline: .now() + 7,
                    execute: toastDismissWorkItem
                )
            }
        }
    }

    private func dismiss() {
        withAnimation(animation) {
            activeToast = nil
        }

        toastDismissWorkItem?.cancel()
    }
}

// MARK: - Show Toast Action

/// Holds the `showToast` closure, so it's created once per root.
private final class ShowToastAction {
    var action: ((Toast) -> Void)?
}
