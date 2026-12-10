//
//  View+DemoStatusBar.swift
//  Planner
//
//  Created by Alex Green on 12/7/26.
//

import SwiftUI

extension View {
    /// Hides the status bar when the app launches with `-hideStatusBar`, for recording demo videos.
    /// Note: Full-screen covers control their own status bar, so apply this to each one too.
    /// Does nothing outside DEBUG builds.
    func demoStatusBarHidden() -> some View {
        #if DEBUG
            statusBarHidden(DemoData.hidesStatusBar)
        #else
            self
        #endif
    }
}
