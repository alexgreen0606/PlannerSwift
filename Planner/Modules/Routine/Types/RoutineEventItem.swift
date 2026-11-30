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

// MARK: - Draft

/// An in-memory editing buffer for a `RoutineEventItem` being edited inline in a list.
///
/// Drafts are owned by `ListEngine` (keyed by the series' `stableId`) so they survive row
/// re-creation while editing. Full edits happen through `DraftRoutineEventSeries`.
@Observable
final class RoutineEventItemDraft: ListItemDraft {
    var title: String = ""

    init(item: RoutineEventItem) {
        sync(from: item)
    }

    /// Updates this draft to match the item.
    func sync(from item: RoutineEventItem) {
        title = item.title
    }

    /// Updates the item to match this draft.
    func commit(to item: RoutineEventItem) {
        commitTitle(to: item)
    }

    /// Special handler called before creating new items.
    func commitTitle(to item: RoutineEventItem) {
        let trimmedTitle = title.trimmed

        // Note: Only split the version when the title actually changed.
        guard trimmedTitle != item.title,
            let version = item.series.editableVersion(on: item.todaystamp)
        else {
            return
        }

        version.title = trimmedTitle
    }
}
