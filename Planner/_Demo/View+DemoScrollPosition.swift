//
//  View+DemoScrollPosition.swift
//  Planner
//
//  Created by Alex Green on 12/19/26.
//

import SwiftUI

extension View {
    /// Binds a scroll position and reports the content offset, for the calendar demo video.
    /// Does nothing outside DEBUG builds or other demo scenes.
    func demoScrollPosition(
        _ position: Binding<ScrollPosition>,
        offset: Binding<CGFloat>
    ) -> some View {
        #if DEBUG
            modifier(DemoScrollPositionModifier(position: position, offset: offset))
        #else
            self
        #endif
    }
}

#if DEBUG
    private struct DemoScrollPositionModifier: ViewModifier {
        @Binding var position: ScrollPosition
        @Binding var offset: CGFloat

        // Note: The scene is fixed at launch, so this branch never changes the view's identity.
        func body(content: Content) -> some View {
            if DemoData.scene == .calendar {
                content
                    .scrollPosition($position)
                    .onScrollGeometryChange(for: CGFloat.self) { geometry in
                        geometry.contentOffset.y + geometry.contentInsets.top
                    } action: { _, newValue in
                        offset = newValue
                    }
            } else {
                content
            }
        }
    }
#endif
