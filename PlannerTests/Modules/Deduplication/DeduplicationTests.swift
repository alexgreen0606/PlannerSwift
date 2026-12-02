//
//  DeduplicationTests.swift
//  PlannerTests
//

import Foundation
import SwiftData
import Testing

@testable import Planner

@MainActor
@Suite("Deduplication")
struct DeduplicationTests {

    // MARK: - Survivor

    @Test("The oldest copy survives, breaking ties with the synced tiebreaker")
    func survivorIsOldest() throws {
        let env = try TestEnvironment()

        let newer = ChecklistItem(title: "Newer", type: .folder)
        let older = ChecklistItem(title: "Older", type: .folder)
        older.createdAt = Date(timeIntervalSince1970: 0)
        env.context.insert(newer)
        env.context.insert(older)

        #expect([newer, older].survivor === older)

        // Legacy rows tie on `distantPast`, so the lower stableId wins on every device.
        let legacyA = ChecklistItem(type: .folder)
        let legacyB = ChecklistItem(type: .folder)
        legacyA.createdAt = .distantPast
        legacyB.createdAt = .distantPast
        env.context.insert(legacyA)
        env.context.insert(legacyB)

        let expected =
            legacyA.stableId.uuidString < legacyB.stableId.uuidString
            ? legacyA : legacyB
        #expect([legacyA, legacyB].survivor === expected)
        #expect([legacyB, legacyA].survivor === expected)
    }

    // MARK: - Root Folder

    @Test("Creates the root folder only when none exists")
    func ensureRootFolderCreatesOnce() throws {
        let env = try TestEnvironment()

        env.context.ensureRootFolder()
        env.context.ensureRootFolder()

        #expect(try parentlessItems(env).count == 1)
    }

    @Test("Merges duplicate roots into the oldest, keeping every item in order")
    func mergesDuplicateRoots() throws {
        let env = try TestEnvironment()

        let root = ChecklistItem(title: "Checklists", type: .folder)
        root.createdAt = .distantPast
        env.context.insert(root)
        let rootChild = ChecklistItem(title: "Root child", sortIndex: 512, parent: root)
        env.context.insert(rootChild)

        let duplicate = ChecklistItem(title: "Checklists", type: .folder)
        env.context.insert(duplicate)
        let duplicateChildB = ChecklistItem(title: "B", sortIndex: 1024, parent: duplicate)
        let duplicateChildA = ChecklistItem(title: "A", sortIndex: 512, parent: duplicate)
        env.context.insert(duplicateChildB)
        env.context.insert(duplicateChildA)

        try env.context.save()

        env.context.deduplicateRootFolders()

        let parentless = try parentlessItems(env)
        #expect(parentless.count == 1)
        #expect(parentless.first === root)

        let titles = root.safeItems
            .sorted { $0.sortIndex < $1.sortIndex }
            .map(\.title)
        #expect(titles == ["Root child", "A", "B"])
        #expect(root.safeItems.allSatisfy { $0.parent === root })

        let allItems = try env.context.fetch(FetchDescriptor<ChecklistItem>())
        #expect(allItems.count == 4)
    }

    @Test("Re-homes orphaned items into the root")
    func rehomesOrphans() throws {
        let env = try TestEnvironment()

        env.context.ensureRootFolder()

        let orphan = ChecklistItem(title: "Orphan", type: .checklist)
        env.context.insert(orphan)
        try env.context.save()

        env.context.deduplicateRootFolders()

        let parentless = try parentlessItems(env)
        #expect(parentless.count == 1)
        #expect(parentless.first?.type == .folder)
        #expect(orphan.parent === parentless.first)
    }

    @Test("Never treats an orphan as the root")
    func orphanIsNeverRoot() throws {
        let env = try TestEnvironment()

        let orphan = ChecklistItem(title: "Orphan", type: .checklist)
        orphan.createdAt = .distantPast
        env.context.insert(orphan)
        try env.context.save()

        // An orphan alone doesn't count as a root, so one is created.
        env.context.ensureRootFolder()
        env.context.deduplicateRootFolders()

        let parentless = try parentlessItems(env)
        #expect(parentless.count == 1)
        #expect(parentless.first?.type == .folder)
        #expect(orphan.parent?.type == .folder)
    }

    // MARK: - Settings

    @Test("Merges duplicate settings into the oldest")
    func mergesDuplicateSettings() throws {
        let env = try TestEnvironment()

        let original = env.settings
        original.createdAt = .distantPast
        original.hiddenCalendarIds = ["work"]
        original.calendarIconMap = ["work": "briefcase"]

        let duplicate = Settings()
        duplicate.hiddenCalendarIds = ["school"]
        duplicate.calendarIconMap = ["work": "star", "school": "book"]
        let home = Location(
            name: "Home",
            latitude: 0,
            longitude: 0,
            timeZoneIdentifier: "America/Chicago"
        )
        duplicate.homeLocation = home
        env.context.insert(duplicate)
        env.context.insert(home)
        try env.context.save()

        env.context.deduplicateSettings()

        let settings = try env.context.fetch(FetchDescriptor<Settings>())
        #expect(settings.count == 1)
        #expect(settings.first === original)
        #expect(original.hiddenCalendarIds == ["work", "school"])
        #expect(original.calendarIconMap == ["work": "briefcase", "school": "book"])
        #expect(original.homeLocation === home)
    }

    // MARK: - Planner

    @Test("Merges duplicate planners into the oldest")
    func mergesDuplicatePlanners() throws {
        let env = try TestEnvironment()
        let datestamp = env.datestamp(daysFromToday: 3)

        let original = Planner(datestamp: datestamp)
        original.createdAt = .distantPast
        env.context.insert(original)

        let trip = Trip()
        env.context.insert(trip)

        let duplicate = Planner(datestamp: datestamp)
        duplicate.excludeRoutine = true
        duplicate.showCompleted = true
        duplicate.trip = trip
        env.context.insert(duplicate)
        try env.context.save()

        #expect(env.context.getPlanner(for: datestamp) === original)

        env.context.deduplicatePlanners(for: datestamp)

        let planners = try env.context.fetch(
            FetchDescriptor<Planner>(predicate: Planner.planners(datestamp: datestamp))
        )
        #expect(planners.count == 1)
        #expect(planners.first === original)
        #expect(original.excludeRoutine == true)
        #expect(original.showCompleted)
        #expect(original.trip === trip)
    }

    @Test("TodayService recovers when its cached planner is merged away")
    func todayServiceSurvivesMerge() throws {
        let env = try TestEnvironment()

        // Caches today's planner (created now).
        let before = env.todayService.todayStartOfDay

        // An older copy syncs in, so the cached one loses the merge.
        let older = Planner(datestamp: env.todaystamp)
        older.createdAt = .distantPast
        env.context.insert(older)
        try env.context.save()

        env.context.deduplicatePlanners(for: env.todaystamp)

        #expect(env.todayService.todayStartOfDay == before)
        #expect(env.context.getPlanner(for: env.todaystamp) === older)
    }

    // MARK: - Helpers

    private func parentlessItems(_ env: TestEnvironment) throws -> [ChecklistItem] {
        try env.context.fetch(
            FetchDescriptor(predicate: ChecklistItem.parentlessItems)
        )
    }
}
