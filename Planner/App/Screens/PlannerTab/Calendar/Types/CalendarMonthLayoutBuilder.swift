//
//  CalendarMonthLayoutBuilder.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import EventKit
import Foundation
import SwiftData
import SwiftDate

enum CalendarMonthLayoutBuilder {
    /// Builds the layout for a month grid.
    ///
    /// - Parameters:
    ///   - days: The month grid (7 per week). Nil entries are padding cells.
    ///   - ekEventItems: Every calendar event overlapping the grid's range, paired with its
    ///     Planner state (used for completion).
    ///   - plannerEvents: Every planner event that may land in the grid.
    ///   - customizedRoutineEventStates: Every customized routine occurrence that may land in the grid.
    ///     Generic occurrences are never shown on the calendar.
    ///   - birthdayThumbnails: Contact thumbnails keyed by contact identifier.
    ///   - laneCount: Number of lanes each week can show. The rest are counted as remaining.
    ///   - activeQuery: The active search query, if any.
    static func build(
        days: [CalendarDay?],
        ekEventItems: [PlannerItem],
        birthdayThumbnails: [String: Data],
        plannerEvents: [PlannerEvent],
        customizedRoutineEventStates: [RoutineEventPlannerState],
        laneCount: Int,
        activeQuery: PlannerSearchQuery?
    ) -> CalendarMonthLayout {
        let query = activeQuery?.isDefault == false ? activeQuery : nil

        let validDays = days.compactMap { $0 }
        let indexByDatestamp = Dictionary(
            validDays.map { ($0.datestamp, $0.gridIndex) },
            uniquingKeysWith: { first, _ in first }
        )

        var occurrences: [(item: CalendarItem, indices: [Int])] = []

        /// Insertion order, used as the final tie-breaker when ranking.
        var insertionOrder: [CalendarItemID: Int] = [:]

        func add(_ item: CalendarItem, _ indices: [Int]) {
            guard !indices.isEmpty else { return }

            var item = item
            item.spansMultipleDays = indices.count > 1

            insertionOrder[item.id] = occurrences.count
            occurrences.append((item, indices.sorted()))
        }

        // MARK: Trips

        var tripIndices: [PersistentIdentifier: (Trip, [Int])] = [:]

        for day in validDays {
            guard let trip = day.planner?.trip else { continue }

            if let query, trip.searchQueryScore(query) == nil {
                continue
            }

            tripIndices[trip.persistentModelID, default: (trip, [])].1.append(
                day.gridIndex
            )
        }

        // Note: Sorted by first day so insertion order is deterministic.
        for (id, entry) in tripIndices.sorted(by: {
            ($0.value.1.first ?? 0) < ($1.value.1.first ?? 0)
        }) {
            add(
                CalendarItem(
                    id: .trip(id),
                    kind: .trip(entry.0),
                    title: entry.0.title,
                    priority: .trip,
                    isCompleted: false,
                    sortDate: nil
                ),
                entry.1
            )
        }

        // MARK: Calendar Events

        for ekEventItem in ekEventItems {
            guard let ekEvent = ekEventItem.ekEvent,
                let startDate = ekEvent.startDate,
                let endDate = ekEvent.endDate
            else { continue }

            var indices: [Int]

            if ekEvent.isAllDay {
                indices = allDayDatestamps(
                    startDate: startDate,
                    endDate: endDate,
                    timeZoneId: ekEvent.timeZone?.identifier
                )
                .compactMap { indexByDatestamp[$0] }
            } else {
                indices = validDays.filter { day in
                    (startDate < day.end && endDate > day.start)
                        || (startDate >= day.start && startDate < day.end)
                }
                .map(\.gridIndex)
            }

            if let query {
                indices = indices.filter { index in
                    guard let day = days[index] else { return false }
                    return ekEvent.searchQueryScore(query, in: day.datestamp)
                        != nil
                }
            }

            guard let firstIndex = indices.min(),
                let firstDay = days[firstIndex]
            else { continue }

            let id = CalendarItemID.plannerItem(ekEventItem.id)
            let title = ekEvent.title ?? ""

            if let contactId = ekEvent.birthdayContactIdentifier {
                add(
                    CalendarItem(
                        id: id,
                        kind: .birthday(
                            PlannerBirthdayItem(
                                ekEvent: ekEvent,
                                contactIdentifier: contactId,
                                thumbnailData: birthdayThumbnails[contactId]
                            )
                        ),
                        title: title,
                        priority: .birthday,
                        isCompleted: false,
                        sortDate: nil
                    ),
                    indices
                )
                continue
            }

            let isTimedSingleDay =
                !ekEvent.isAllDay
                && indices.count == 1
                && startDate >= firstDay.start

            if isTimedSingleDay {
                let isCompleted = ekEventItem.isCompleted

                // Note: Searches include completed events.
                if isCompleted && query == nil {
                    continue
                }

                add(
                    CalendarItem(
                        id: id,
                        kind: .ekEvent(ekEvent),
                        title: title,
                        priority: .timedCalendar,
                        isCompleted: isCompleted,
                        sortDate: startDate
                    ),
                    indices
                )
            } else {
                add(
                    CalendarItem(
                        id: id,
                        kind: .ekEvent(ekEvent),
                        title: title,
                        priority: .allDay,
                        isCompleted: false,
                        sortDate: nil
                    ),
                    indices
                )
            }
        }

        // MARK: Planner Events

        for event in plannerEvents {
            guard event.eKEventContext == nil else { continue }

            if event.isCompleted && query == nil {
                continue
            }

            var indices: [Int]

            if let time = event.time {
                indices = validDays.filter {
                    time >= $0.start && time < $0.end
                }
                .map(\.gridIndex)
            } else if let datestamp = event.datestamp,
                let index = indexByDatestamp[datestamp]
            {
                indices = [index]
            } else {
                continue
            }

            if let query {
                indices = indices.filter { index in
                    guard let day = days[index] else { return false }
                    return event.searchQueryScore(query, in: day.datestamp)
                        != nil
                }
            }

            add(
                CalendarItem(
                    id: .plannerItem(.plannerEvent(event.stableId)),
                    kind: .plannerEvent(event),
                    title: event.title,
                    priority: event.time != nil ? .timedUnique : .untimedUnique,
                    isCompleted: event.isCompleted,
                    sortDate: event.time
                        ?? event.datestamp.flatMap { event.sortDate(in: $0) }
                ),
                indices
            )
        }

        // MARK: Routine Events

        for state in customizedRoutineEventStates {
            guard let series = state.series else { continue }

            if state.isCompleted && query == nil {
                continue
            }

            var indices: [Int]

            if let time = state.time {
                indices = validDays.filter {
                    time >= $0.start && time < $0.end
                }
                .map(\.gridIndex)
            } else if let index = indexByDatestamp[
                state.datestamp ?? state.originDatestamp
            ] {
                indices = [index]
            } else {
                continue
            }

            guard let firstIndex = indices.first, let landingDay = days[firstIndex]
            else { continue }

            // Note: Uses the origin day's planner region when it's in the grid.
            let originRegion =
                indexByDatestamp[state.originDatestamp]
                .flatMap { days[$0]?.region }
                ?? landingDay.region

            let occurrence = RoutineEventOccurrence(
                series: series,
                originDatestamp: state.originDatestamp,
                originStartOfDay: state.originDatestamp.startOfDay(
                    in: originRegion
                ),
                state: state
            )

            // Note: Completion customizes a state without modifying it. Show only real edits.
            if let version = occurrence.version,
                state.customizedContentMatches(
                    version,
                    originStartOfDay: occurrence.originStartOfDay
                )
            {
                continue
            }

            if let query, occurrence.searchQueryScore(query) == nil {
                continue
            }

            add(
                CalendarItem(
                    id: .plannerItem(
                        .routineEvent(
                            seriesId: series.stableId,
                            originDatestamp: state.originDatestamp
                        )
                    ),
                    kind: .routineEvent(occurrence),
                    title: occurrence.title,
                    priority: state.time != nil ? .timedRoutine : .untimedRoutine,
                    isCompleted: state.isCompleted,
                    sortDate: state.time
                        ?? state.sortDate(
                            in: state.datestamp ?? state.originDatestamp
                        )
                ),
                indices
            )
        }

        // MARK: Rank

        occurrences.sort { lhs, rhs in
            let l = lhs.item
            let r = rhs.item

            if l.priority != r.priority {
                return l.priority < r.priority
            }

            if let lDate = l.sortDate, let rDate = r.sortDate, lDate != rDate {
                return lDate < rDate
            }

            if l.title != r.title {
                return l.title.localizedStandardCompare(r.title)
                    == .orderedAscending
            }

            return (insertionOrder[l.id] ?? 0) < (insertionOrder[r.id] ?? 0)
        }

        // MARK: Layout Weeks

        let weekCount = days.count / 7

        // Note: Weeks are laid out in order so items that wrap onto the next week can keep
        // the lane they had at the end of the previous week.
        var weeks: [CalendarWeekLayout] = []
        var carriedLanes: [CalendarItemID: Int] = [:]

        for week in 0..<weekCount {
            let result = layoutWeek(
                week: week,
                occurrences: occurrences,
                laneCount: laneCount,
                carriedLanes: carriedLanes
            )
            weeks.append(result.layout)
            carriedLanes = result.endingLanes
        }

        return CalendarMonthLayout(weeks: weeks)
    }

    // MARK: - Week Layout

    private static func layoutWeek(
        week: Int,
        occurrences: [(item: CalendarItem, indices: [Int])],
        laneCount: Int,
        carriedLanes: [CalendarItemID: Int]
    ) -> (layout: CalendarWeekLayout, endingLanes: [CalendarItemID: Int]) {
        let weekStart = week * 7
        let weekRange = weekStart..<(weekStart + 7)

        // Split each occurrence into runs of consecutive columns within this week.
        var pending:
            [(
                rank: Int, item: CalendarItem, start: Int, span: Int,
                isContinuation: Bool, continuesAfter: Bool
            )] = []

        for (rank, occurrence) in occurrences.enumerated() {
            let columns =
                occurrence.indices
                .filter { weekRange.contains($0) }
                .map { $0 - weekStart }

            guard var runStart = columns.first,
                let firstIndex = occurrence.indices.first
            else { continue }
            var previous = runStart

            func isContinuation(_ start: Int) -> Bool {
                weekStart + start > firstIndex
            }

            func continuesAfter(_ end: Int) -> Bool {
                occurrence.indices.contains(weekStart + end + 1)
            }

            for column in columns.dropFirst() {
                if column == previous + 1 {
                    previous = column
                    continue
                }

                pending.append(
                    (
                        rank, occurrence.item, runStart,
                        previous - runStart + 1, isContinuation(runStart),
                        continuesAfter(previous)
                    )
                )
                runStart = column
                previous = column
            }

            pending.append(
                (
                    rank, occurrence.item, runStart,
                    previous - runStart + 1, isContinuation(runStart),
                    continuesAfter(previous)
                )
            )
        }

        /// The lane carried over from the previous week, for runs that continue from its last day.
        func carriedLane(
            _ entry: (
                rank: Int, item: CalendarItem, start: Int, span: Int,
                isContinuation: Bool, continuesAfter: Bool
            )
        ) -> Int? {
            guard entry.isContinuation, entry.start == 0 else { return nil }
            return carriedLanes[entry.item.id]
        }

        // Continuations from the previous week's last day claim their carried lanes first so
        // they keep the same vertical position across weeks. They all start on the first column
        // and held distinct lanes on the previous week's last column, so they never collide.
        // Then higher priority first. Within a priority, longer spans first so they claim
        // consistent lanes across the week.
        pending.sort { lhs, rhs in
            switch (carriedLane(lhs), carriedLane(rhs)) {
            case (let l?, let r?): return l < r
            case (.some, nil): return true
            case (nil, .some): return false
            case (nil, nil): break
            }

            if lhs.item.priority != rhs.item.priority {
                return lhs.item.priority < rhs.item.priority
            }

            if lhs.span != rhs.span {
                return lhs.span > rhs.span
            }

            if lhs.start != rhs.start {
                return lhs.start < rhs.start
            }

            return lhs.rank < rhs.rank
        }

        var occupied: [[Bool]] = []
        var totalCounts = Array(repeating: 0, count: 7)
        var visibleCounts = Array(repeating: 0, count: 7)
        var segments: [CalendarSegment] = []
        var endingLanes: [CalendarItemID: Int] = [:]

        for entry in pending {
            let columns = entry.start..<(entry.start + entry.span)

            var lane = 0

            if let carried = carriedLane(entry) {
                lane = carried
            } else {
                while lane < occupied.count,
                    columns.contains(where: { occupied[lane][$0] })
                {
                    lane += 1
                }
            }

            while lane >= occupied.count {
                occupied.append(Array(repeating: false, count: 7))
            }

            if columns.upperBound == 7 {
                endingLanes[entry.item.id] = lane
            }

            for column in columns {
                occupied[lane][column] = true
                totalCounts[column] += 1
            }

            guard lane < laneCount else { continue }

            for column in columns {
                visibleCounts[column] += 1
            }

            segments.append(
                CalendarSegment(
                    item: entry.item,
                    startColumn: entry.start,
                    span: entry.span,
                    lane: lane,
                    isContinuation: entry.isContinuation,
                    continuesAfter: entry.continuesAfter
                )
            )
        }

        return (
            CalendarWeekLayout(
                segments: segments,
                remainingCounts: zip(totalCounts, visibleCounts).map { $0 - $1 }
            ),
            endingLanes
        )
    }

    // MARK: - Helpers

    private static func allDayDatestamps(
        startDate: Date,
        endDate: Date,
        timeZoneId: String?
    ) -> [String] {
        guard
            let timeZone = TimeZone(
                identifier: timeZoneId ?? TimeZone.current.identifier
            )
        else {
            return []
        }

        var calendar = Calendar.gregorian
        calendar.timeZone = timeZone

        var current = calendar.startOfDay(for: startDate)
        let end = calendar.startOfDay(for: endDate)

        var datestamps: [String] = []

        while current <= end {
            datestamps.append(
                DatestampFormatter.datestamp(from: current, timeZone: timeZone)
            )

            guard
                let next = calendar.date(byAdding: .day, value: 1, to: current)
            else { break }

            current = next
        }

        return datestamps
    }
}
