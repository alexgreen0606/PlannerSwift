//
//  View+DemoToolbar.swift
//  Planner
//
//  Created by Alex Green on 12/7/26.
//

import SwiftUI

extension View {
    /// Hides the navigation bar's buttons for the calendar demo video.
    /// Does nothing outside DEBUG builds.
    func demoToolbarHidden() -> some View {
        #if DEBUG
            toolbarVisibility(
                DemoData.hidesToolbar ? .hidden : .automatic,
                for: .navigationBar
            )
        #else
            self
        #endif
    }
}
