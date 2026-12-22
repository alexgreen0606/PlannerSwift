//
//  RoutineEventVersion.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftData
import SwiftDate

/// The content of a routine event series, and the weekdays it appears on, over a range of days.
///
/// Applies to a half-open range of days: `[startDatestamp, endDatestamp)`. A version is never
/// rewritten once it has applied to a past day. Instead, it is ended today and a new version starts
/// today ("version splitting"), so past planners keep showing exactly what they showed at the time.
@Model
final class RoutineEventVersion {

    var title: String = ""
    var notes: String = ""

    /// A wall-clock time stored in UTC (only the hour and minute are meaningful).
    /// Nil when the event is untimed.
    var time: Date?

    /// Note: Arrays of primitives can't be queried by SwiftData. Filter in memory.
    var weekdayRawValues: [String] = []

    /// The first day the version applies to.
    var startDatestamp: String = ""

    /// The first day the version no longer applies to. Nil when the version applies indefinitely.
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

// MARK: - Extension Helpers

extension RoutineEventVersion {
    var weekdays: Set<Weekday> {
        get {
            Set(weekdayRawValues.compactMap(Weekday.init(rawValue:)))
        }
        set {
            // Note: Sorted so equal sets always store equal arrays.
            weekdayRawValues = newValue.sorted { $0.index < $1.index }
                .map(\.rawValue)
        }
    }

    func includes(_ weekday: Weekday) -> Bool {
        weekdayRawValues.contains(weekday.rawValue)
    }

    /// The version's wall-clock time placed on the given day, in the day's time zone.
    /// Nil when the version is untimed.
    func date(on startOfDay: DateInRegion) -> Date? {
        guard let time else {
            return nil
        }

        let utcTime = DateInRegion(time, region: .gregorianUTC)

        let dateInRegion = DateInRegion(
            year: startOfDay.year,
            month: startOfDay.month,
            day: startOfDay.day,
            hour: utcTime.hour,
            minute: utcTime.minute,
            second: 0,
            region: startOfDay.region
        )

        return dateInRegion.date
    }

    // MARK: Datestamp Range

    func isActive(on datestamp: String) -> Bool {
        guard startDatestamp <= datestamp else {
            return false
        }

        guard let endDatestamp else {
            return true
        }

        return datestamp < endDatestamp
    }

    /// True when editing the version today would change a past day, so the edit must
    /// be made on a new version instead.
    func requiresSplit(toEditOn todaystamp: String) -> Bool {
        startDatestamp < todaystamp
    }
}
