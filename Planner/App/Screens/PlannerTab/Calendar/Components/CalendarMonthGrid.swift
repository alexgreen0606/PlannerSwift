//
//  CalendarMonthGrid.swift
//  Planner
//
//  Created by Alex Green on 11/18/26.
//

import SwiftDate
import SwiftUI

// MARK: - Week

/// A week of the calendar: its day cells, with its items layered on top once its month loads.
///
/// The cells show immediately as a shell. After the week has been on screen for `LOAD_DELAY`,
/// it retains its month in the store, which starts that month's loader. A week scrolled past
/// quickly, or a calendar revealed behind a dismissing planner, never starts one.
struct CalendarWeekView: View {
    let monthOffset: Int
    let week: Int
    /// The 7 datestamps of this week. Nil entries are padding cells.
    let datestamps: [String?]
    let store: CalendarMonthStore
    let settings: Settings
    let namespace: Namespace.ID

    private let LOAD_DELAY: Duration = .milliseconds(350)

    /// Whether this week currently retains its month in the store.
    @State private var isRetained = false
    
    // MARK: Body

    var body: some View {
        CalendarWeekRowView(
            datestamps: datestamps,
            namespace: namespace
        )
        .overlay(alignment: .top) {
            if let layout = store.content(for: monthOffset).layout {
                CalendarWeekItemsView(
                    layout: layout.week(week),
                    settings: settings
                )
            }
        }
        .task {
            try? await Task.sleep(for: LOAD_DELAY)
            guard !Task.isCancelled, !isRetained else { return }

            store.retain(monthOffset)
            isRetained = true
        }
        .onDisappear {
            // Note: Holds the month's loader only while this week is on screen.
            guard isRetained else { return }

            store.release(monthOffset)
            isRetained = false
        }
    }
}

// MARK: - Loader Host

/// Runs a loader for each month the store has active, and publishes each month's layout to it.
///
/// Lives outside the lazy stack, so a month's loader isn't torn down while any of its weeks are
/// still on screen. Draws nothing.
struct CalendarMonthLoaderHostView: View {
    let store: CalendarMonthStore
    let settings: Settings
    
    // MARK: Body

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

// MARK: - Week ID

/// Identifies a week row as a scroll target.
struct CalendarWeekID: Hashable {
    let monthOffset: Int
    let week: Int
}

// MARK: - Title

/// The month's short name, centered above its first day.
///
/// Separate from the grid so scrolling to a month lands on its first week, not this label.
struct CalendarMonthTitleView: View {
    let datestamps: [String?]
    
    // MARK: Body

    @ViewBuilder
    var body: some View {
        if let firstColumn = datestamps.firstIndex(where: { $0 != nil }),
            let firstDatestamp = datestamps[firstColumn]
        {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { column in
                    Text(firstDatestamp.conciseMonth)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.label)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)
                        // Note: Every column holds the text so the row keeps its height.
                        .opacity(column == firstColumn ? 1 : 0)
                }
            }
        }
    }
}
