//
//  CalendarMonthLoaderHost.swift
//  Planner
//
//  Created by Alex Green on 11/18/26.
//

import SwiftUI

/// Runs a loader for each month the store has active, and publishes each month's layout to it.
///
/// Lives outside the lazy stack, so a month's loader isn't torn down while any of its weeks are
/// still on screen. Draws nothing.
struct CalendarMonthLoaderHostView: View {
    let store: CalendarMonthStore
    let settings: Settings
    
    // MARK: - Body

    var body: some View {
        ZStack {
            ForEach(store.activeMonthOffsets.sorted(), id: \.self) { monthOffset in
                CalendarMonthLoaderView(
                    datestamps: CalendarDatestampCache.shared.datestamps(
                        forMonthstamp: CalendarDatestampCache.shared.monthstamp(
                            for: monthOffset
                        )
                    ),
                    laneCount: CalendarWeekRowView.LANE_COUNT,
                    settings: settings
                ) { layout in
                    Color.clear
                        .onChange(of: layout.id, initial: true) { _, _ in
                            let content = store.content(for: monthOffset)

                            // Note: A restarted loader begins without its EventKit events. Keep
                            // showing the cached layout until they arrive, so chips don't flicker.
                            guard layout.isComplete || content.layout == nil else { return }

                            content.layout = layout
                        }
                }
            }
        }
        .frame(width: 0, height: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
