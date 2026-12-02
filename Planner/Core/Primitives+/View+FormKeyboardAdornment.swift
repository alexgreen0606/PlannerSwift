//
//  View+FormKeyboardAdornment.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import SwiftUI

extension View {
    /// Pins a form's keyboard controls (ex: a done button) above the keyboard on a clear background.
    ///
    /// Note: Uses `safeAreaInset` instead of `safeAreaBar`, which blurs the content behind the bar.
    func formKeyboardAdornment<Content: View>(
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            content()
                .padding(.top, 16)
        }
    }
}
