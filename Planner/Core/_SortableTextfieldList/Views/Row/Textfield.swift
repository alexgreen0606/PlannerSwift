//
//  Textfield.swift
//  Planner
//
//  Created by Alex Green on 12/1/25.
//

import SwiftUI
import UIKit

struct TextfieldView: UIViewRepresentable {
    @Binding var text: String
    var shouldResign: Bool
    var isFocused: Bool
    var onBeginEditing: () -> Void
    var onEndEditing: () -> Void
    var onEnter: () -> Void
    /// Hands the owner the text view, so it can resign it directly (see `EditorSession.textView`).
    var onAttach: (UITextView) -> Void

    func makeUIView(context: Context) -> UITextView {
        let textField = UITextView()

        textField.delegate = context.coordinator

        textField.isEditable = true
        textField.isSelectable = true
        textField.isScrollEnabled = false
        textField.isUserInteractionEnabled = true

        textField.font = UIFont.systemFont(ofSize: ListLayout.FONT_SIZE)
        textField.backgroundColor = .clear

        textField.textContainerInset = .zero
        textField.textContainer.lineFragmentPadding = 0
        textField.setContentCompressionResistancePriority(
            .defaultLow,
            for: .horizontal
        )

        return textField
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        onAttach(uiView)

        if uiView.text != text {
            uiView.text = text
        }

        if shouldResign, uiView.isFirstResponder {
            // List has requested blur. Resign the first responder.
            uiView.resignFirstResponder()
            return
        }

        // Note: Focus is applied once per request, not on every update. SwiftUI can re-run this with
        // the row's last-rendered values before the row re-renders (ex: while the keyboard hides
        // after a blur). Re-applying that stale request steals focus back from the list.
        guard isFocused else {
            context.coordinator.hasAppliedFocus = false
            return
        }

        guard !context.coordinator.hasAppliedFocus else { return }

        if !uiView.isFirstResponder {
            // Item has requested focus. Make it the first responder.
            uiView.becomeFirstResponder()
        }

        // Note: Off screen, becoming the first responder can be deferred until the view joins a
        // window, so the request stays open (see `textViewDidBeginEditing`).
        context.coordinator.hasAppliedFocus = uiView.isFirstResponder
    }

    /// Sizes the text view to fit its text at SwiftUI's proposed width.
    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiView: UITextView,
        context: Context
    ) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else {
            return nil
        }

        let fittedSize = uiView.sizeThatFits(
            CGSize(width: width, height: .greatestFiniteMagnitude)
        )

        return CGSize(width: width, height: fittedSize.height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: TextfieldView

        /// Whether the current focus request has been fulfilled. Reset once focus is no longer
        /// requested.
        var hasAppliedFocus = false

        init(_ parent: TextfieldView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            // Note: Updating the binding makes SwiftUI re-measure the row (see `sizeThatFits`).
            parent.text = textView.text
        }

        func textViewDidBeginEditing(_: UITextView) {
            hasAppliedFocus = true
            parent.onBeginEditing()
        }

        func textViewDidEndEditing(_: UITextView) {
            parent.onEndEditing()
        }

        /// Titles are single paragraphs. The return key submits the item instead of adding a newline,
        /// and newlines in pasted text become spaces.
        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText replacement: String
        ) -> Bool {
            guard replacement.contains(where: \.isNewline) else {
                return true
            }

            if replacement.allSatisfy(\.isNewline) {
                parent.onEnter()
                return false
            }

            let sanitized = replacement
                .split(whereSeparator: \.isNewline)
                .joined(separator: " ")

            guard
                let start = textView.position(
                    from: textView.beginningOfDocument,
                    offset: range.location
                ),
                let end = textView.position(from: start, offset: range.length),
                let textRange = textView.textRange(from: start, to: end)
            else {
                return false
            }

            // Note: Replacing through `UITextInput` keeps undo and cursor placement intact.
            textView.replace(textRange, withText: sanitized)
            parent.text = textView.text
            return false
        }
    }
}
