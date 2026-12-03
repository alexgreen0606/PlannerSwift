//
//  PlannerPositionTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import SwiftDate
import Testing

@testable import Planner

@MainActor
@Suite("Planner Positions")
struct PlannerPositionTests {

    // MARK: - Per-Planner Positions

    @Test("An item keeps a separate position in each planner it appears in")
    func positionsAreKeptPerPlanner() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: 0, hour: 9)
        let otherPlannerSortDate = env.time(daysFromToday: 1, hour: 20)
        event.setSortDate(otherPlannerSortDate, in: env.datestamp(daysFromToday: 1))

        // Drag the event within today's planner.
        let movedSortDate = env.time(daysFromToday: 0, hour: 3)
        env.context.setSortDate(movedSortDate, for: env.item(event, daysFromToday: 0))

        #expect(env.item(event, daysFromToday: 0).sortDate == movedSortDate)
        #expect(env.item(event, daysFromToday: 1).sortDate == otherPlannerSortDate)
    }

    @Test("An item with no position in its planner (ex: moved outside the app) is placed at the top")
    func unplacedItemIsPlacedAtTop() throws {
        let env = try TestEnvironment()
        let morning = env.makeUntimedEvent(daysFromToday: 0, hour: 9)
        let afternoon = env.makeUntimedEvent(daysFromToday: 0, hour: 15)

        // The event still holds its position from yesterday's planner.
        let movedIn = env.makeUntimedEvent(daysFromToday: -1, hour: 20)
        movedIn.datestamp = env.todaystamp

        #expect(env.item(movedIn, daysFromToday: 0).placement(todaystamp: env.todaystamp) == .top)

        env.openPlanner(daysFromToday: 0)

        #expect(env.listEvents(daysFromToday: 0) == [movedIn, morning, afternoon])
        #expect(env.item(movedIn, daysFromToday: 0).placement(todaystamp: env.todaystamp) == nil)
    }

    @Test("Several new items are placed together at the top, keeping their order")
    func newItemsKeepTheirOrder() throws {
        let env = try TestEnvironment()
        let existing = env.makeUntimedEvent(daysFromToday: 0, hour: 9)
        let early = env.makeTimedEvent(daysFromToday: 0, hour: 13)
        let late = env.makeTimedEvent(daysFromToday: 0, hour: 18)
        early.sortDates = [:]
        late.sortDates = [:]

        env.openPlanner(daysFromToday: 0)

        #expect(env.listEvents(daysFromToday: 0) == [early, late, existing])
    }

    // MARK: - Moving Between Planners

    @Test("Shifted items are placed together at the top of their new planner, keeping their order")
    func shiftedItemsKeepTheirOrder() throws {
        let env = try TestEnvironment()
        let first = env.makeUntimedEvent(daysFromToday: 0, hour: 9)
        let second = env.makeUntimedEvent(daysFromToday: 0, hour: 15)
        let tomorrow = env.makeUntimedEvent(daysFromToday: 1, hour: 6)

        let shiftedCount = env.context.shiftPlannerItems(
            [env.item(second, daysFromToday: 0), env.item(first, daysFromToday: 0)],
            days: 1.days,
            sourceDatestamp: env.todaystamp,
            destinationDatestamp: env.datestamp(daysFromToday: 1),
            todayService: env.todayService,
            ekEventStore: env.ekEventStore,
            settings: env.settings
        )

        #expect(shiftedCount == 2)
        #expect(env.listEvents(daysFromToday: 1) == [first, second, tomorrow])

        // The items left today's planner, so their positions there are dropped.
        #expect(env.sortDate(of: first, daysFromToday: 0) == nil)
        #expect(env.sortDate(of: second, daysFromToday: 0) == nil)
    }

    @Test("An item moved back into a planner it left is placed at the top again")
    func movedBackItemIsPlacedAgain() throws {
        let env = try TestEnvironment()
        let event = env.makeUntimedEvent(daysFromToday: 0, hour: 20)
        let other = env.makeUntimedEvent(daysFromToday: 0, hour: 9)

        for (source, destination) in [(0, 1), (1, 0)] {
            _ = env.context.shiftPlannerItems(
                [env.item(event, daysFromToday: source)],
                days: (destination - source).days,
                sourceDatestamp: env.datestamp(daysFromToday: source),
                destinationDatestamp: env.datestamp(daysFromToday: destination),
                todayService: env.todayService,
                ekEventStore: env.ekEventStore,
                settings: env.settings
            )
        }

        #expect(env.listEvents(daysFromToday: 0) == [event, other])
        #expect(event.sortDates.keys.sorted() == [env.todaystamp])
    }

    // MARK: - Legacy Migration

    @Test("Legacy sort dates are keyed by the planners they apply to")
    func migratesLegacySortDates() throws {
        let env = try TestEnvironment()
        let userDefaults = try #require(UserDefaults(suiteName: UUID().uuidString))

        let untimed = PlannerEvent(datestamp: env.todaystamp)
        untimed.sortDate = env.time(daysFromToday: 0, hour: 9)
        env.context.insert(untimed)

        let timed = PlannerEvent(datestamp: env.todaystamp)
        timed.time = env.time(daysFromToday: 2, hour: 14)
        timed.datestamp = nil
        timed.sortDate = env.time(daysFromToday: 2, hour: 10)
        env.context.insert(timed)

        let alreadyMigrated = env.makeUntimedEvent(daysFromToday: 0, hour: 15)
        let migratedSortDates = alreadyMigrated.sortDates
        alreadyMigrated.sortDate = env.time(daysFromToday: 0, hour: 1)

        env.context.migrateLegacySortDates(userDefaults: userDefaults)

        #expect(untimed.sortDates == [env.todaystamp: untimed.sortDate])
        // Timed items keep sharing one position across the planners they could appear in.
        #expect(env.sortDate(of: timed, daysFromToday: 2) == timed.sortDate)
        #expect(alreadyMigrated.sortDates == migratedSortDates)
        #expect(env.listEvents(daysFromToday: 0) == [untimed, alreadyMigrated])
    }

    @Test("The legacy sort date migration only runs once")
    func legacyMigrationRunsOnce() throws {
        let env = try TestEnvironment()
        let userDefaults = try #require(UserDefaults(suiteName: UUID().uuidString))

        env.context.migrateLegacySortDates(userDefaults: userDefaults)

        let event = PlannerEvent(datestamp: env.todaystamp)
        event.sortDate = env.time(daysFromToday: 0, hour: 9)
        env.context.insert(event)

        env.context.migrateLegacySortDates(userDefaults: userDefaults)

        #expect(event.sortDates.isEmpty)
    }
}
