//
//  CloudSyncMonitorTests.swift
//  PlannerTests
//

import Combine
import Foundation
import Testing

@testable import Planner

@MainActor
@Suite("Cloud Sync Monitor")
struct CloudSyncMonitorTests {

    @Test("Imports settle once, after the last import in a burst finishes")
    func settlesOncePerBurst() async throws {
        let monitor = CloudSyncMonitor()
        var settledCount = 0
        let subscription = monitor.importsSettled.sink { settledCount += 1 }
        defer { subscription.cancel() }

        for _ in 0..<2 {
            let importId = UUID()
            monitor.update(importId: importId, isFinished: false)
            #expect(monitor.isImporting)
            monitor.update(importId: importId, isFinished: true)
            #expect(!monitor.isImporting)
        }

        #expect(settledCount == 0)
        try await Task.sleep(for: .seconds(2))
        #expect(settledCount == 1)
    }

    @Test("Imports already running when observed still settle")
    func settlesWhenObservedMidImport() async throws {
        let monitor = CloudSyncMonitor()
        let importId = UUID()
        monitor.update(importId: importId, isFinished: false)

        var settledCount = 0
        let subscription = monitor.importsSettled.sink { settledCount += 1 }
        defer { subscription.cancel() }

        try await Task.sleep(for: .seconds(1.5))
        #expect(settledCount == 0)

        monitor.update(importId: importId, isFinished: true)
        try await Task.sleep(for: .seconds(2))
        #expect(settledCount == 1)
    }

    @Test("Nothing settles when no import runs")
    func idleNeverSettles() async throws {
        let monitor = CloudSyncMonitor()
        var settledCount = 0
        let subscription = monitor.importsSettled.sink { settledCount += 1 }
        defer { subscription.cancel() }

        try await Task.sleep(for: .seconds(1.5))
        #expect(settledCount == 0)
    }
}
