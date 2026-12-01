//
//  RoutineActionMenu.swift
//  Planner
//
//  Created by Alex Green on 4/7/26.
//

import SwiftData
import SwiftUI

struct RoutineActionMenuView: View {
    let sortedItems: [RoutineEventItem]
    let weekday: Weekday

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService

    @State private var showDeleteRoutineConfirmation = false

    private var deleteConfig: ConfirmationConfig {
        ConfirmationConfig.deleteRoutine(weekday: weekday, delete: deleteRoutine)
    }

    // MARK: - Body

    var body: some View {
        Menu("", systemImage: "ellipsis") {
            SelectItemsButtonView<RoutineEventItem>(
                itemsLabel: "Events",
                hasVisibleItem: !sortedItems.isEmpty
            )

            deleteActionMenu
        }

        // MARK: Delete Routine Confirmation

        .withConfirmation(
            deleteConfig,
            isPresented: $showDeleteRoutineConfirmation
        )
    }

    // MARK: - View Builders

    private var deleteActionMenu: some View {
        Menu {
            deleteRoutineButton
        } label: {
            Label(
                "Delete Options",
                systemImage: "trash"
            )
        }
    }

    private var deleteRoutineButton: some View {
        Button(role: .destructive) {
            showDeleteRoutineConfirmation = true
        } label: {
            Text("Delete Routine")
        }
        .disabled(sortedItems.isEmpty)
    }

    // MARK: - Functions

    private func deleteRoutine() {
        modelContext.removeRoutineEventSeries(
            sortedItems.map(\.series),
            from: weekday,
            todayStartOfDay: todayService.todayStartOfDay,
            ekEventStore: calendarService.ekEventStore
        )
    }
}
