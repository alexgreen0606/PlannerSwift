//
//  SelectedRoutineEventActions.swift
//  Planner
//
//  Created by Alex Green on 4/7/26.
//

import SwiftData
import SwiftUI

struct SelectedRoutineEventActionsView: View {
    @Binding var showTransferSheet: Bool
    let weekday: Weekday
    let namespace: Namespace.ID

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var listEngine: ListEngine<RoutineEventItem>
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService

    private var deleteConfirmation: ConfirmationConfig {
        ConfirmationConfig.bulkRemoveRoutineEventsFromWeekday(
            items: listEngine.selectedItems,
            weekday: weekday,
            remove: removeSelectedItemsFromWeekday,
            delete: endSelectedItemsEverywhere
        )
    }

    // MARK: - Body

    var body: some View {
        HStack {
            DeleteSelectedButtonView<RoutineEventItem>(
                confirmationConfig: deleteConfirmation
            )

            Spacer()

            TransferSelectedButtonView<RoutineEventItem>(
                showTransferSheet: $showTransferSheet,
                systemImage: "plus.square.on.square",
                namespace: namespace
            )
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Functions

    private func removeSelectedItemsFromWeekday() {
        let selectedSeries = listEngine.selectedItems.map(\.series)

        listEngine.clearSelections()

        DispatchQueue.main.async {
            modelContext.removeRoutineEventSeries(
                selectedSeries,
                from: weekday,
                todayStartOfDay: todayService.todayStartOfDay,
                ekEventStore: calendarService.ekEventStore
            )

            DispatchQueue.main.async(execute: listEngine.toggleSelectMode)
        }
    }

    private func endSelectedItemsEverywhere() {
        let selectedSeries = listEngine.selectedItems.map(\.series)

        listEngine.clearSelections()

        DispatchQueue.main.async {
            modelContext.endRoutineEventSeries(
                selectedSeries,
                todayStartOfDay: todayService.todayStartOfDay,
                ekEventStore: calendarService.ekEventStore
            )

            DispatchQueue.main.async(execute: listEngine.toggleSelectMode)
        }
    }
}
