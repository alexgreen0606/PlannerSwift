//
//  RoutineEventForm.swift
//  Planner
//
//  Created by Alex Green on 4/6/26.
//

import SwiftData
import SwiftDate
import SwiftUI

/// Edits a routine event series as of today.
struct RoutineEventFormView: View {
    private let series: RoutineEventSeries
    private let sourceWeekday: Weekday
    private let sourceSortedItems: [RoutineEventItem]
    private let openRoutine: (Weekday) -> Void

    init(
        series: RoutineEventSeries,
        sourceWeekday: Weekday,
        sourceSortedItems: [RoutineEventItem],
        todaystamp: String,
        openRoutine: @escaping (Weekday) -> Void
    ) {
        self.series = series
        self.sourceWeekday = sourceWeekday
        self.sourceSortedItems = sourceSortedItems
        self.openRoutine = openRoutine

        _draft = State(
            initialValue: DraftRoutineEventSeries(
                series: series,
                todaystamp: todaystamp
            )
        )
    }

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @Environment(\.showToast) private var showToast
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService

    @State private var draft: DraftRoutineEventSeries

    @State private var showDeleteConfirmation = false
    @State private var showTimePicker = false
    @State private var hasTitleAutoFocused = false

    @FocusState private var isTitleFocused
    @FocusState private var isNotesFocused: Bool

    private var canSave: Bool {
        !draft.title.trimmed.isEmpty
            && !draft.weekdays.isEmpty
    }

    private var dateInUtc: DateInRegion? {
        guard draft.hasTime else {
            return nil
        }

        return DateInRegion(draft.date, region: .UTC)
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                FormTitleFieldView(
                    text: $draft.title,
                    hasAutoFocused: $hasTitleAutoFocused,
                    isFocused: $isTitleFocused
                )

                daysSection
                detailsSection

                FormNotesFieldView(
                    notes: $draft.notes,
                    isFocused: $isNotesFocused
                )
            }
            .toolbar {
                cancelButton

                FormSaveButtonView(canSave: canSave, save: saveSeries)

                deleteButton
            }
            .navigationTitle("Edit Recurring Event")
            .navigationBarTitleDisplayMode(.inline)
        }
        .safeAreaBar(edge: .bottom) {
            keyboardAdornment
        }

        // MARK: Blur the title field whenever the weekdays change.
        .onChange(of: draft.weekdays) { _, _ in
            isTitleFocused = false
        }
    }

    // MARK: - Toolbars

    @ToolbarContentBuilder
    private var cancelButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            CancelButtonView(cancel: {
                isTitleFocused = false

                if series.version(on: todayService.todaystamp)?.title.trimmed
                    .isEmpty ?? true
                {
                    // The title was empty when this sheet was opened. Remove the event.
                    removeFromSourceWeekday()
                }

                dismiss()
            })
        }
    }

    @ToolbarContentBuilder
    private var deleteButton: some ToolbarContent {
        ToolbarItem(placement: .bottomBar) {
            ActionButtonView(
                label: "Delete Recurring Event",
                systemImage: "trash",
                color: Color.red,
                onTap: {
                    showDeleteConfirmation = true
                }
            )
            .withConfirmation(
                deleteRoutineEventConfig(
                    title: draft.title.trimmed,
                    inForm: true,
                    delete: endSeries
                ),
                isPresented: $showDeleteConfirmation
            )
        }
        .sharedBackgroundVisibility(.hidden)
    }

    // MARK: - View Builders

    private var detailsSection: some View {
        Section {
            timeField
            timePicker
        }
        .listSectionSeparator(.hidden)
    }

    private var daysSection: some View {
        Section {
            WeekdayPickerView(selectedWeekdays: $draft.weekdays)
        }
        .listSectionMargins(.vertical, 0)
        .discreetListItem()
    }

    private var timeField: some View {
        Group {
            if let dateInUtc {
                FormLabelView(
                    systemImageName: "clock",
                    value: Time(timeInRegion: dateInUtc),
                    onTap: togglePicker
                )
            } else {
                FormLabelView(
                    systemImageName: "clock",
                    value: "Add Time"
                ) {
                    draft.hasTime = true
                    togglePicker()
                }
            }
        }
        .listRowSeparator(showTimePicker ? .hidden : .visible)
    }

    @ViewBuilder
    private var timePicker: some View {
        if showTimePicker {
            VStack {
                DatePicker(
                    "",
                    selection: $draft.date,
                    displayedComponents: .hourAndMinute
                )
                .datePickerStyle(.wheel)
                .environment(\.timeZone, .gmt)

                ActionButtonView(
                    label: "Remove Time",
                    systemImage: "xmark"
                ) {
                    draft.hasTime = false
                    togglePicker()
                }
            }
            .listRowInsets(.top, 0)
        }
    }

    @ViewBuilder
    private var keyboardAdornment: some View {
        if isNotesFocused {
            HStack {
                Spacer()

                GlassIconButtonView(
                    systemImageName: "checkmark",
                    onTap: {
                        isNotesFocused = false
                    }
                )
            }
            .padding(8)
        }
    }

    // MARK: - Functions

    private func saveSeries() {
        modelContext.updateRoutineEventSeries(
            series,
            with: draft,
            sourceSortedItems: sourceSortedItems,
            todayStartOfDay: todayService.todayStartOfDay,
            ekEventStore: calendarService.ekEventStore
        )

        dismiss()

        showNotification()
    }

    private func endSeries() {
        dismiss()

        modelContext.endRoutineEventSeries(
            [series],
            todayStartOfDay: todayService.todayStartOfDay,
            ekEventStore: calendarService.ekEventStore
        )
    }

    private func removeFromSourceWeekday() {
        modelContext.removeRoutineEventSeries(
            [series],
            from: sourceWeekday,
            todayStartOfDay: todayService.todayStartOfDay,
            ekEventStore: calendarService.ekEventStore
        )
    }

    /// Shown when the event leaves the routine it was opened from.
    private func showNotification() {
        let selectedWeekdays = draft.weekdays

        guard !selectedWeekdays.contains(sourceWeekday) else { return }

        let subtitle: LocalizedStringKey? = {
            guard selectedWeekdays.count == 1,
                let weekday = selectedWeekdays.first
            else { return nil }

            return LocalizedStringKey(weekday.label)
        }()

        let customSubtitle: AnyView? = {
            if selectedWeekdays.count < 2 {
                return nil
            }

            return AnyView(
                WeekdaySpreadView(
                    selected: selectedWeekdays,
                    accentColor: Color.label
                )
            )
        }()

        let onClick: (() -> Void)? = {
            guard selectedWeekdays.count == 1,
                let weekday = selectedWeekdays.first
            else { return nil }

            return { openRoutine(weekday) }
        }()

        showToast(
            Toast(
                title: "Successfully moved recurring event!",
                subtitle: subtitle,
                customSubtitle: customSubtitle,
                iconConfig: IconConfig(
                    name: "arrow.left.arrow.right",
                    primaryColor: Color.label,
                    secondaryColor: Color.label
                ),
                action: onClick
            )
        )
    }

    private func togglePicker() {
        isTitleFocused = false

        withAnimation {
            showTimePicker.toggle()
        }
    }
}
