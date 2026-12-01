//
//  TestEnvironment.swift
//  PlannerTests
//

import EventKit
import Foundation
import SwiftData
import SwiftDate
import SwiftUI

@testable import Planner

/// Captures every toast the code under test tries to show.
@MainActor
final class ToastRecorder {
    private(set) var toasts: [Toast] = []

    var showToast: (Toast) -> Void {
        { [weak self] in self?.toasts.append($0) }
    }
}

/// An isolated, in-memory copy of the app's data stack and services.
/// Each test creates its own, so tests never share or persist data.
@MainActor
struct TestEnvironment {
    let container: ModelContainer
    let context: ModelContext
    let settings: Settings
    let todayService: TodayService
    let plannerCoverStore: PlannerCoverStore
    let ekEventStore = EKEventStore()
    let toastRecorder = ToastRecorder()

    init() throws {
        // Matches the schema in `PlannerApp`.
        let schema = Schema([
            Settings.self,
            Location.self,
            Trip.self,
            Planner.self,
            PlannerEvent.self,
            PlannerWeather.self,
            ChecklistItem.self,
            RoutineEventSeries.self,
            RoutineEventVersion.self,
            RoutineEventPlacement.self,
            RoutineEventPlannerState.self,
            EkEventPlannerState.self,
            EKEventContext.self,
            Routine.self,
            RoutineEvent.self,
            RoutineEventContext.self,
            RoutineEventRecordContext.self,
        ])

        container = try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
        )
        context = container.mainContext

        settings = Settings()
        context.insert(settings)

        todayService = TodayService(settings: settings, modelContext: context)
        plannerCoverStore = PlannerCoverStore(settings: settings)
    }

    // MARK: - Dates

    var todayStartOfDay: DateInRegion { todayService.todayStartOfDay }
    var todaystamp: String { todayService.todaystamp }

    /// The datestamp `days` away from today (negative for the past).
    func datestamp(daysFromToday days: Int) -> String {
        (todayStartOfDay + days.days).datestamp
    }

    /// A point in time `hour` hours into the day `days` away from today.
    func time(daysFromToday days: Int, hour: Double) -> Date {
        (todayStartOfDay + days.days).date.addingTimeInterval(hour * 60 * 60)
    }

    func planner(daysFromToday days: Int) -> Planner {
        context.getPlanner(for: datestamp(daysFromToday: days))
    }

    // MARK: - Factories

    /// Inserts an untimed planner event into the planner `days` away from today.
    @discardableResult
    func makeUntimedEvent(
        daysFromToday days: Int,
        hour: Double = 12,
        isFlagged: Bool = false,
        isCompleted: Bool = false
    ) -> PlannerEvent {
        let event = PlannerEvent(
            datestamp: datestamp(daysFromToday: days),
            sortDate: time(daysFromToday: days, hour: hour)
        )
        event.isFlagged = isFlagged
        event.isCompleted = isCompleted
        context.insert(event)
        return event
    }

    /// Inserts a timed planner event at `hour` on the day `days` away from today.
    @discardableResult
    func makeTimedEvent(
        daysFromToday days: Int,
        hour: Double,
        isFlagged: Bool = false
    ) -> PlannerEvent {
        let date = time(daysFromToday: days, hour: hour)
        let event = PlannerEvent(datestamp: datestamp(daysFromToday: days), sortDate: date)
        // Timed events are placed by time, not datestamp (matches `updatePlannerEvent`).
        event.time = date
        event.datestamp = nil
        event.isFlagged = isFlagged
        context.insert(event)
        return event
    }

    /// Inserts an untimed routine series that appears every day, and returns its occurrence
    /// in the planner `days` away from today.
    func makeRoutineOccurrence(daysFromToday days: Int) -> RoutineEventOccurrence {
        let series = RoutineEventSeries()
        context.insert(series)

        let version = RoutineEventVersion(
            series: series,
            title: "Routine",
            notes: "",
            time: nil,
            weekdays: Set(Weekday.allCases),
            startDatestamp: datestamp(daysFromToday: -365)
        )
        context.insert(version)

        let originStartOfDay = todayStartOfDay + days.days

        return RoutineEventOccurrence(
            series: series,
            originDatestamp: originStartOfDay.datestamp,
            originStartOfDay: originStartOfDay,
            state: nil
        )
    }

    // MARK: - User Actions

    /// Simulates toggling the flag from the keyboard toolbar while editing an item inline,
    /// then committing the edit (the same path as `PlannerContentsList.handleItemChange`).
    func setFlagInline(_ isFlagged: Bool, on item: PlannerItem, in planner: Planner) {
        let draft = PlannerItemDraft(item: item)
        draft.isFlagged = isFlagged
        draft.commit(to: item)

        context.handlePlannerItemChange(
            item,
            in: planner,
            startOfDay: planner.startOfDay(settings: settings),
            plannerLocation: nil,
            todaystamp: todaystamp,
            ekEventStore: ekEventStore,
            showToast: toastRecorder.showToast,
            todayService: todayService,
            plannerCoverStore: plannerCoverStore,
            settings: settings
        )
    }

    /// The untimed and timed planner events in the planner `days` away from today, in list order.
    func listEvents(daysFromToday days: Int) -> [PlannerEvent] {
        context.getSortedListEvents(on: todayStartOfDay + days.days)
    }
}

// MARK: - Toast Inspection

extension Toast {
    /// The localization key of the title. Interpolated values appear as format specifiers (ex: `%@`).
    var titleKey: String? {
        Mirror(reflecting: title).children
            .first { $0.label == "key" }?
            .value as? String
    }
}
