//
//  DraftRoutineEventSeries.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftDate

/// The editing buffer for the routine event form. Edits the series as of today.
struct DraftRoutineEventSeries {
    var title: String = ""
    var notes: String = ""
    /// A wall-clock time stored in UTC. Only used when `hasTime` is true.
    var date: Date
    var hasTime: Bool = false
    var weekdays: Set<Weekday> = []

    /// Creates a draft for a brand new series.
    init() {
        date = Self.defaultDate()
    }

    /// Builds a draft from the series as it appears today.
    init(series: RoutineEventSeries, todaystamp: String) {
        let version = series.version(on: todaystamp)

        title = version?.title ?? ""
        notes = version?.notes ?? ""
        date = version?.time ?? Self.defaultDate()
        hasTime = version?.time != nil
        weekdays = series.weekdays(on: todaystamp)
    }
}

// MARK: - Extension Helpers

extension DraftRoutineEventSeries {
    var time: Date? {
        hasTime ? date : nil
    }

    func differs(from version: RoutineEventVersion) -> Bool {
        title.trimmed != version.title
            || notes.trimmed != version.notes
            || time != version.time
            || weekdays != version.weekdays
    }

    /// Updates the series to match this draft, splitting the active version if needed.
    ///
    /// Note: Weekday side effects (positioning added weekdays and deleting occurrences of removed
    /// weekdays) are handled by `ModelContext.updateRoutineEventSeries`.
    func commit(to series: RoutineEventSeries, todaystamp: String) {
        guard let current = series.version(on: todaystamp),
            differs(from: current),
            let version = series.editableVersion(on: todaystamp)
        else {
            return
        }

        version.title = title.trimmed
        version.notes = notes.trimmed
        version.time = time
        version.weekdays = weekdays
    }

    // MARK: Helpers

    /// Now, rounded down to the start of the hour, stored as a UTC wall-clock time.
    static func defaultDate() -> Date {
        let hour = DateInRegion(Date(), region: .gregorianLocal).hour

        return DateInRegion(
            year: 2000,
            month: 6,
            day: 6,
            hour: hour,
            minute: 0,
            second: 0,
            region: .gregorianUTC
        ).date
    }
}
