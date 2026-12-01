//
//  TransferRoutineEventsForm.swift
//  Planner
//
//  Created by Alex Green on 4/8/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

struct TransferRoutineEventsFormView: View {
    private let sourceWeekday: Weekday
    private let sourceSortedItems: [RoutineEventItem]
    private let openRoutine: (Weekday) -> Void

    init(
        sourceWeekday: Weekday,
        sourceSortedItems: [RoutineEventItem],
        openRoutine: @escaping (Weekday) -> Void
    ) {
        self.sourceWeekday = sourceWeekday
        self.sourceSortedItems = sourceSortedItems
        self.openRoutine = openRoutine

        _destinationWeekdays = State(initialValue: [sourceWeekday])
    }

    @Environment(\.showToast) private var showToast
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService
    @EnvironmentObject private var listEngine: ListEngine<RoutineEventItem>

    @State private var destinationWeekdays: Set<Weekday> = []

    private var canSave: Bool {
        !destinationWeekdays.isEmpty
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WeekdayPickerView(selectedWeekdays: $destinationWeekdays)
                        .listRowInsets(.top, 0)
                }
                .listSectionMargins(.top, 0)
                .discreetListItem()
            }
            .scrollDisabled(true)
            .toolbar {
                FormSaveButtonView(canSave: canSave, save: handleTransfer)
            }
            .navigationTitle("Duplicate Recurring Events")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.height(110)])
    }

    // MARK: - Functions

    private func handleTransfer() {
        modelContext.setRoutineEventSeriesWeekdays(
            listEngine.selectedItems.map(\.series),
            to: destinationWeekdays,
            sourceSortedItems: sourceSortedItems,
            todayStartOfDay: todayService.todayStartOfDay,
            ekEventStore: calendarService.ekEventStore
        )

        dismiss()

        DispatchQueue.main.async {
            let eventCount = listEngine.selectedItems.count

            listEngine.toggleSelectMode()

            DispatchQueue.main.async {
                showNotification(eventCount: eventCount)
            }
        }
    }

    private func showNotification(eventCount: Int) {
        guard !destinationWeekdays.contains(sourceWeekday) else {
            return
        }

        let title: LocalizedStringKey =
            "Successfully \(destinationWeekdays.count > 1 ? "duplicated" : "moved") ^[\(eventCount) recurring event](inflect: true)!"

        var subtitle: LocalizedStringKey?
        var customSubtitle: AnyView?
        var action: (() -> Void)?

        if destinationWeekdays.count == 1 {
            if let destinationWeekday = destinationWeekdays.first {
                subtitle = "\(destinationWeekday.label)s"

                action = {
                    openRoutine(destinationWeekday)
                }
            }
        } else {
            customSubtitle = AnyView(
                WeekdaySpreadView(
                    selected: destinationWeekdays,
                    accentColor: Color.label
                )
            )
        }

        showToast(
            Toast(
                title: title,
                subtitle: subtitle,
                customSubtitle: customSubtitle,
                iconConfig: IconConfig(
                    name: "arrow.left.arrow.right",
                    primaryColor: Color.label,
                    secondaryColor: Color.label
                ),
                action: action
            )
        )
    }
}
