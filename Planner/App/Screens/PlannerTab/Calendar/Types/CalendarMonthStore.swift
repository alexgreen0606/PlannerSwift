//
//  CalendarMonthStore.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Observation

/// The calendar's shared month content.
///
/// Week rows are separate lazy rows, so a month's content can't live inside any one of them.
/// Instead, week rows on screen retain their month, and `CalendarMonthLoaderHostView` runs a loader
/// for each retained month and publishes its layout here. Layouts stay cached after their month
/// is released, so scrolling back shows the last layout while the loader starts again.
@Observable
final class CalendarMonthStore {
    /// Months with at least one week row on screen, whose loaders are running.
    private(set) var activeMonthOffsets: Set<Int> = []

    @ObservationIgnored private var retainCounts: [Int: Int] = [:]
    @ObservationIgnored private var contents: [Int: Content] = [:]

    /// A month's content. Observed per month, so a new layout only updates that month's weeks.
    func content(for monthOffset: Int) -> Content {
        if let content = contents[monthOffset] {
            return content
        }

        let content = Content()
        contents[monthOffset] = content
        return content
    }

    func retain(_ monthOffset: Int) {
        let count = retainCounts[monthOffset, default: 0] + 1
        retainCounts[monthOffset] = count

        if count == 1 {
            activeMonthOffsets.insert(monthOffset)
        }
    }

    func release(_ monthOffset: Int) {
        guard let count = retainCounts[monthOffset] else { return }

        if count > 1 {
            retainCounts[monthOffset] = count - 1
        } else {
            retainCounts[monthOffset] = nil
            activeMonthOffsets.remove(monthOffset)
        }
    }
}

// MARK: - Content

extension CalendarMonthStore {
    /// One month's loaded content.
    @Observable
    final class Content {
        /// Nil until the month first loads.
        var layout: CalendarMonthLayout?
    }
}
