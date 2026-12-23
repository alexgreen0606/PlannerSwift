//
//  LegacyRoutineMigrationTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import Testing

@testable import Planner

@MainActor
@Suite("Legacy Routine Migration")
struct LegacyRoutineMigrationTests {

    // MARK: - Helpers

    func makeLegacyContext(_ env: TestEnvironment) -> RoutineEventContext {
        let context = RoutineEventContext()
        context.title = "Gym"
        env.context.insert(context)
        return context
    }

    @discardableResult
    func addWeekday(
        _ weekday: Weekday,
        to context: RoutineEventContext,
        _ env: TestEnvironment
    ) -> RoutineEvent {
        let routine = Routine(weekdayRawValue: weekday.rawValue)
        env.context.insert(routine)

        let routineEvent = RoutineEvent(
            routine: routine,
            routineEventContext: context,
            sortDate: .now
        )
        env.context.insert(routineEvent)
        return routineEvent
    }

    func migrate(_ env: TestEnvironment) {
        env.context.migrateLegacyRoutines(
            todayStartOfDay: env.todayStartOfDay,
            settings: env.settings
        )
    }

    func legacyContexts(_ env: TestEnvironment) throws -> [RoutineEventContext] {
        try env.context.fetch(FetchDescriptor<RoutineEventContext>())
    }

    func series(_ env: TestEnvironment) throws -> [RoutineEventSeries] {
        try env.context.fetch(FetchDescriptor<RoutineEventSeries>())
    }

    // MARK: - Tests

    @Test("A legacy routine event keeps its weekdays")
    func migratesWeekdays() throws {
        let env = try TestEnvironment()
        let context = makeLegacyContext(env)
        addWeekday(.Monday, to: context, env)
        addWeekday(.Friday, to: context, env)

        migrate(env)

        let migrated = try #require(try series(env).first)
        #expect(migrated.weekdays(on: env.todaystamp) == [.Monday, .Friday])
        #expect(try legacyContexts(env).isEmpty)
    }

    @Test("A legacy routine event waits for its weekdays to arrive from CloudKit")
    func waitsForWeekdays() throws {
        let env = try TestEnvironment()
        let context = makeLegacyContext(env)

        migrate(env)

        #expect(try legacyContexts(env).count == 1)
        #expect(try series(env).isEmpty)

        addWeekday(.Monday, to: context, env)
        migrate(env)

        let migrated = try #require(try series(env).first)
        #expect(migrated.weekdays(on: env.todaystamp) == [.Monday])
        #expect(try legacyContexts(env).isEmpty)
    }

    @Test("A legacy routine event waits for the routines of its weekdays to arrive from CloudKit")
    func waitsForRoutines() throws {
        let env = try TestEnvironment()
        let context = makeLegacyContext(env)
        let routineEvent = addWeekday(.Monday, to: context, env)
        let routine = routineEvent.routine
        routineEvent.routine = nil

        migrate(env)

        #expect(try legacyContexts(env).count == 1)
        #expect(try series(env).isEmpty)

        routineEvent.routine = routine
        migrate(env)

        #expect(try series(env).first?.weekdays(on: env.todaystamp) == [.Monday])
    }
}
