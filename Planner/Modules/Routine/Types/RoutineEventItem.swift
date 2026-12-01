//
//  RoutineEventItem.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation

/// The in-memory row model for a routine event series within one weekday's routine, as of today.
///
/// Content is read live from the series (rather than captured) because editing may split the
/// active version.
struct RoutineEventItem: ListItem {
    typealias Draft = RoutineEventItemDraft

    let series: RoutineEventSeries
    let weekday: Weekday
    let todaystamp: String

    /// Nil when the series doesn't appear in the weekday's routine today.
    init?(
        series: RoutineEventSeries,
        weekday: Weekday,
        todaystamp: String
    ) {
        guard series.appears(on: weekday, on: todaystamp),
            series.placement(for: weekday) != nil
        else {
            return nil
        }

        self.series = series
        self.weekday = weekday
        self.todaystamp = todaystamp
    }
}

// MARK: - Extension Helpers

extension RoutineEventItem {
    var id: UUID {
        series.stableId
    }

    var version: RoutineEventVersion? {
        series.version(on: todaystamp)
    }

    var placement: RoutineEventPlacement? {
        series.placement(for: weekday)
    }

    var title: String {
        version?.title ?? ""
    }

    var notes: String {
        version?.notes ?? ""
    }

    /// A wall-clock time stored in UTC.
    var time: Date? {
        version?.time
    }

    var sortDate: Date {
        placement?.sortDate ?? .distantFuture
    }

    var weekdays: Set<Weekday> {
        series.weekdays(on: todaystamp)
    }
}
