//
//  CalendarWeek.swift
//  Planner
//
//  Created by Alex Green on 11/18/26.
//

import SwiftUI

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
    
    // MARK: - Body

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
