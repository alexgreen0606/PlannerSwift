//
//  RoutineEventVersion.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftData

/// The content of a routine event series, and the weekdays it appears on, over a range of days.
@Model
final class RoutineEventVersion: DatestampRanged {

    var title: String = ""
    var notes: String = ""

    /// A wall-clock time stored in UTC (only the hour and minute are meaningful).
    /// Nil when the event is untimed.
    var time: Date?

    /// Note: Arrays of primitives can't be queried by SwiftData. Filter in memory.
    var weekdayRawValues: [String] = []

    var startDatestamp: String = ""
    var endDatestamp: String?

    // MARK: Parent
    var series: RoutineEventSeries?

    init(
        series: RoutineEventSeries,
        title: String,
        notes: String,
        time: Date?,
        weekdays: Set<Weekday>,
        startDatestamp: String,
        endDatestamp: String? = nil
    ) {
        self.title = title
        self.notes = notes
        self.time = time
        self.startDatestamp = startDatestamp
        self.endDatestamp = endDatestamp

        self.series = series
        series.versions.safeAppend(self)

        self.weekdays = weekdays
    }

    // MARK: Create from a form draft.
    convenience init(
        series: RoutineEventSeries,
        draft: DraftRoutineEventSeries,
        startDatestamp: String
    ) {
        self.init(
            series: series,
            title: draft.title.trimmed,
            notes: draft.notes.trimmed,
            time: draft.time,
            weekdays: draft.weekdays,
            startDatestamp: startDatestamp
        )
    }

    // MARK: Split from an existing version.
    /// Continues the source version from `startDatestamp` onward. The caller is responsible for
    /// ending the source version.
    init(
        splitFrom source: RoutineEventVersion,
        startDatestamp: String
    ) {
        self.title = source.title
        self.notes = source.notes
        self.time = source.time
        self.weekdayRawValues = source.weekdayRawValues
        self.startDatestamp = startDatestamp
        self.endDatestamp = source.endDatestamp

        self.series = source.series
        source.series?.versions.safeAppend(self)
    }
}
