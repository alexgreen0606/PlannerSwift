//
//  TodayService.swift
//  Planner
//
//  Created by Alex Green on 12/5/25.
//

import Combine
import Foundation
import Fuse
import SwiftData
import SwiftDate
import SwiftUI

@MainActor
final class TodayService: ObservableObject {
    private let settings: Settings
    private let modelContext: ModelContext

    init(settings: Settings, modelContext: ModelContext) {
        self.settings = settings
        self.modelContext = modelContext

        let todaystamp = TodayService.makeTodaystamp()

        let (minDatestamp, maxDatestamp) = Self.plannerBounds(
            around: todaystamp
        )

        CalendarDatestampCache.shared.update(
            currentMonthstamp: todaystamp.monthstamp
        )

        next30Datestamps = getNext30Datestamps()

        self.todaystamp = todaystamp
        self.minDatestamp = minDatestamp
        self.maxDatestamp = maxDatestamp

        scheduleMidnightUpdate()
    }

    deinit {
        timer?.invalidate()
    }

    /// Number of months before the current month that the planner reaches.
    static let PLANNER_MONTHS_BEHIND = 36

    /// Number of months after the current month that the planner reaches.
    static let PLANNER_MONTHS_AHEAD = 36

    private var timer: Timer?

    /// The first and last days with a planner.
    @Published private(set) var minDatestamp: String
    @Published private(set) var maxDatestamp: String

    /// Planners keyed by datestamp. A cached planner can be deleted when a duplicate merges it away,
    /// so each read checks that it's still alive.
    private var plannerCache: [String: Planner] = [:]

    private var todayPlanner: Planner { planner(for: todaystamp) }
    private var minPlanner: Planner { planner(for: minDatestamp) }
    private var maxPlanner: Planner { planner(for: maxDatestamp) }

    @Published private(set) var todaystamp: String

    @Published private(set) var next30Datestamps: [String]

    /// Spans the full planner bounds, including all of the last day.
    var datePickerBounds: ClosedRange<Date> {
        minStartOfDay.date...maxStartOfDay.dateAtEndOf(.day).date
    }

    /// Spans the full planner bounds, including all of the last day.
    var multiDatePickerBounds: Range<Date> {
        minStartOfDay.date..<maxStartOfDay.date
    }

    var todayStartOfDay: DateInRegion {
        todayPlanner.startOfDay(settings: settings)
    }

    var minStartOfDay: DateInRegion {
        minPlanner.startOfDay(settings: settings)
    }

    var maxStartOfDay: DateInRegion {
        maxPlanner.startOfDay(settings: settings)
    }

    /// Search only looks from today forward, through the end of the
    /// planner bounds.
    var searchBounds: PlannerBounds {
        PlannerBounds(
            minStartOfDay: todayStartOfDay,
            maxStartOfDay: maxStartOfDay
        )
    }

    var monthstamp: String {
        todaystamp.monthstamp
    }

    // MARK: - Builder Functions

    private static func makeTodaystamp() -> String {
        DateInRegion(region: .local).toFormat(
            "yyyy-MM-dd",
            locale: Locale.current
        )
    }

    /// The planner spans from the start of the month three years ago to the
    /// end of the month three years ahead. Searches run from today to the
    /// max bound, which stays within EventKit's four-year predicate limit.
    private static func plannerBounds(
        around todaystamp: String
    ) -> (min: String, max: String) {
        let currentMonthStart =
            todaystamp
            .startOfDay(in: .local)
            .dateAtStartOf(.month)

        return (
            currentMonthStart.dateByAdding(-PLANNER_MONTHS_BEHIND, .month)
                .datestamp,
            currentMonthStart.dateByAdding(PLANNER_MONTHS_AHEAD + 1, .month)
                .dateByAdding(-1, .day)
                .datestamp
        )
    }

    // MARK: - Schedule Functions

    private func scheduleMidnightUpdate() {
        timer?.invalidate()

        let nextMidnight = DateInRegion(region: .local).dateAt(.tomorrowAtStart)

        timer = Timer(
            fire: nextMidnight.date,
            interval: 0,
            repeats: false
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.updateStamp()
            }
        }

        RunLoop.main.add(timer!, forMode: .common)
    }

    private func updateStamp() {
        let previousMonthstamp = monthstamp

        todaystamp = Self.makeTodaystamp()

        if monthstamp != previousMonthstamp {
            CalendarDatestampCache.shared.update(
                currentMonthstamp: monthstamp
            )
        }

        next30Datestamps = getNext30Datestamps()

        (minDatestamp, maxDatestamp) = Self.plannerBounds(
            around: todaystamp
        )

        plannerCache.removeAll()

        scheduleMidnightUpdate()
    }

    private func planner(for datestamp: String) -> Planner {
        if let cached = plannerCache[datestamp],
            !cached.isDeleted,
            cached.modelContext != nil
        {
            return cached
        }

        let planner = modelContext.getPlanner(for: datestamp)
        plannerCache[datestamp] = planner
        return planner
    }
}

// MARK: - Helpers

private func getNext30Datestamps() -> [String] {
    (0..<30).map { offset in
        DateInRegion(region: .local)
            .dateByAdding(offset, .day)
            .datestamp
    }
}
