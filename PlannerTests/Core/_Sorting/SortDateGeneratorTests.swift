//
//  SortDateGeneratorTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

@MainActor
@Suite("SortDateGenerator")
struct SortDateGeneratorTests {

    // MARK: - Fixtures

    /// Minimal stand-in for any sortable event, so the core algorithm can be tested without SwiftData.
    final class FakeEvent {
        var sortDate: Date
        var setCount = 0

        init(_ sortDate: Date) {
            self.sortDate = sortDate
        }
    }

    /// A fixed UTC day so every day is exactly 24 hours (no DST surprises).
    let startOfDay = DateInRegion(
        year: 2026, month: 12, day: 1,
        region: Region(calendar: Calendars.gregorian, zone: Zones.gmt, locale: Locales.english)
    )

    var dayStart: Date { startOfDay.date }
    var dayEnd: Date { (startOfDay + 1.days).date }
    let dayLength: TimeInterval = 24 * 60 * 60

    func hours(_ h: Double) -> Date {
        dayStart.addingTimeInterval(h * 60 * 60)
    }

    func generate(
        count: Int = 1,
        at index: Int,
        in events: [FakeEvent]
    ) -> [Date] {
        SortDateGenerator.generateSortDates(
            count: count,
            at: index,
            in: events,
            startOfDay: startOfDay,
            getSortDate: { $0.sortDate },
            setSortDate: { event, date in
                event.sortDate = date
                event.setCount += 1
            }
        )
    }

    // MARK: - Basic Placement

    @Test("An empty day places a single event at noon")
    func emptyDayIsNoon() {
        #expect(generate(at: 0, in: []) == [hours(12)])
    }

    @Test("Inserting at the top lands halfway between day start and the first event")
    func insertAtTop() {
        let events = [FakeEvent(hours(8)), FakeEvent(hours(16))]
        #expect(generate(at: 0, in: events) == [hours(4)])
    }

    @Test("Inserting between two events lands at their midpoint")
    func insertBetween() {
        let events = [FakeEvent(hours(8)), FakeEvent(hours(16))]
        #expect(generate(at: 1, in: events) == [hours(12)])
    }

    @Test("Inserting at the end lands halfway between the last event and day end")
    func insertAtEnd() {
        let events = [FakeEvent(hours(8)), FakeEvent(hours(16))]
        #expect(generate(at: 2, in: events) == [hours(20)])
    }

    @Test("Out-of-range indices are clamped", arguments: [
        (-5, 4.0),  // clamped to 0 → between day start and 8:00
        (99, 20.0),  // clamped to count → between 16:00 and day end
    ])
    func indexClamping(index: Int, expectedHour: Double) {
        let events = [FakeEvent(hours(8)), FakeEvent(hours(16))]
        #expect(generate(at: index, in: events) == [hours(expectedHour)])
    }

    @Test("Generating does not touch neighbors when there is enough room")
    func noNormalizationWhenRoomExists() {
        let events = [FakeEvent(hours(8)), FakeEvent(hours(16))]
        _ = generate(at: 1, in: events)

        #expect(events.allSatisfy { $0.setCount == 0 })
        #expect(events.map(\.sortDate) == [hours(8), hours(16)])
    }

    // MARK: - Bulk Placement

    @Test("Bulk insertion evenly divides the gap and returns ascending dates")
    func bulkInsertion() {
        let events = [FakeEvent(hours(8)), FakeEvent(hours(16))]
        #expect(generate(count: 3, at: 1, in: events) == [hours(10), hours(12), hours(14)])
    }

    @Test("Bulk insertion into an empty day spreads across the whole day")
    func bulkInsertionEmptyDay() {
        #expect(generate(count: 3, at: 0, in: []) == [hours(6), hours(12), hours(18)])
    }

    @Test("A count of zero returns no dates")
    func zeroCount() {
        #expect(generate(count: 0, at: 0, in: [FakeEvent(hours(8))]).isEmpty)
    }

    // MARK: - Normalization

    @Test("Neighbors closer than the minimum gap trigger normalization of every event")
    func normalizesWhenGapTooSmall() {
        let events = [
            FakeEvent(hours(8)),
            FakeEvent(hours(8).addingTimeInterval(0.00005)),
            FakeEvent(hours(20)),
        ]

        let result = generate(at: 1, in: events)

        // All three events are re-spaced into quarters of the day.
        #expect(events.map(\.sortDate) == [hours(6), hours(12), hours(18)])
        #expect(events.allSatisfy { $0.setCount == 1 })
        // The new date lands between the normalized neighbors.
        #expect(result == [hours(9)])
    }

    @Test("Identical neighbor dates trigger normalization")
    func normalizesIdenticalDates() {
        let events = [FakeEvent(hours(10)), FakeEvent(hours(10))]

        let result = generate(at: 1, in: events)

        #expect(events.map(\.sortDate) == [hours(8), hours(16)])
        #expect(result == [hours(12)])
    }

    @Test("An event sitting exactly at day start triggers normalization when inserting at the top")
    func normalizesAtDayStartBoundary() {
        let events = [FakeEvent(dayStart)]

        let result = generate(at: 0, in: events)

        #expect(events[0].sortDate == hours(12))
        #expect(result == [hours(6)])
    }

    @Test("An event sitting exactly at day end triggers normalization when inserting at the bottom")
    func normalizesAtDayEndBoundary() {
        let events = [FakeEvent(dayEnd)]

        let result = generate(at: 1, in: events)

        #expect(events[0].sortDate == hours(12))
        #expect(result == [hours(18)])
    }

    @Test("Bulk insertion normalizes when the gap can't fit every item")
    func bulkNormalizesWhenGapTooSmall() {
        // 0.0003s gap / 4 intervals = 0.000075s, below the 0.0001s minimum.
        let events = [
            FakeEvent(hours(12)),
            FakeEvent(hours(12).addingTimeInterval(0.0003)),
        ]

        let result = generate(count: 3, at: 1, in: events)

        #expect(events.map(\.sortDate) == [hours(8), hours(16)])
        #expect(result == [hours(10), hours(12), hours(14)])
    }

    @Test("Normalization preserves the original order of events")
    func normalizationPreservesOrder() {
        let base = hours(12)
        let events = (0..<10).map { FakeEvent(base.addingTimeInterval(Double($0) * 0.00001)) }

        let result = generate(at: 5, in: events)

        let dates = events.map(\.sortDate)
        #expect(dates == dates.sorted())
        #expect(Set(dates).count == events.count)
        #expect(dates.first! > dayStart && dates.last! < dayEnd)
        #expect(result[0] > events[4].sortDate && result[0] < events[5].sortDate)
    }

    // MARK: - Positioned Caller

    @Test("Sort dates are read from and written to one planner's position")
    func positionedCallerUsesOnePlanner() throws {
        let container = try ModelContainer(
            for: PlannerEvent.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let datestamp = startOfDay.datestamp
        let otherDatestamp = "2026-12-02"

        let events = [
            PlannerEvent(datestamp: datestamp, sortDates: [datestamp: hours(10), otherDatestamp: hours(1)]),
            PlannerEvent(datestamp: datestamp, sortDates: [datestamp: hours(10), otherDatestamp: hours(2)]),
        ]
        events.forEach(context.insert)

        let result = SortDateGenerator.generateSortDate(
            at: 1,
            in: events,
            startOfDay: startOfDay,
            getSortDate: { $0.sortDate(in: datestamp)! },
            setSortDate: { $0.setSortDate($1, in: datestamp) }
        )

        #expect(events.map { $0.sortDate(in: datestamp) } == [hours(8), hours(16)])
        #expect(result == hours(12))
        // Positions in other planners are untouched.
        #expect(events.map { $0.sortDate(in: otherDatestamp) } == [hours(1), hours(2)])
    }

    // MARK: - Evenly Spaced Dates

    @Test("evenlySpacedDates divides the range between its bounds")
    func evenlySpacedDates() {
        #expect(
            SortDateGenerator.evenlySpacedDates(count: 3, after: hours(0), before: hours(8))
                == [hours(2), hours(4), hours(6)]
        )
        #expect(SortDateGenerator.evenlySpacedDates(count: 0, after: hours(0), before: hours(8)).isEmpty)
    }
}
