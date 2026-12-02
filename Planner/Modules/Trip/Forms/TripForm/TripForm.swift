//
//  TripForm.swift
//  Planner
//
//  Created by Alex Green on 3/21/26.
//

import SwiftData
import SwiftUI

struct TripFormView: View {
    private let sourceTrip: Trip?
    private let settings: Settings
    private let onSave: ((Trip) -> Void)?

    init(
        sourceTrip: Trip? = nil,
        settings: Settings,
        onSave: ((Trip) -> Void)? = nil
    ) {
        self.sourceTrip = sourceTrip
        self.settings = settings
        self.onSave = onSave

        var draftTrip = DraftTrip()
        if let sourceTrip {
            draftTrip.title = sourceTrip.title
            draftTrip.selectedDates = sourceTrip.dateComponents
            draftTrip.location = sourceTrip.location
            draftTrip.excludeRoutines = sourceTrip.excludeRoutines
        }

        _draftTrip = State(initialValue: draftTrip)
        _showDatePicker = State(initialValue: sourceTrip == nil)
    }

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var todayService: TodayService
    @EnvironmentObject private var plannerListService: PlannerListService

    @State private var draftTrip: DraftTrip

    @FocusState private var isTitleFocused
    @State private var hasTitleAutoFocused = false

    @State private var showDatePicker: Bool = false
    @State private var existingTripDatestamps: Set<String> = []

    @State private var showDeleteConfirmation = false

    private var isNewTrip: Bool {
        sourceTrip == nil
    }

    private var canSave: Bool {
        !draftTrip.title.trimmed.isEmpty
            && !draftTrip.selectedDates.isEmpty
            && datesError == nil
    }

    private var datesLabel: String {
        let sortedDatestamps = draftTrip.datestamps.sorted()

        guard let firstDatestamp = sortedDatestamps.first,
            let lastDatestamp = sortedDatestamps.last
        else {
            return "Select Dates"
        }

        return tripDateRangeLabel(
            firstDatestamp: firstDatestamp,
            lastDatestamp: lastDatestamp,
            todaystamp: todayService.todaystamp
        )
    }

    private var dayCountLabel: LocalizedStringKey {
        "^[\(draftTrip.selectedDates.count) day](inflect: true)"
    }

    private var datesError: String? {
        guard
            let dateConflict = existingTripDatestamps.intersection(
                draftTrip.datestamps
            ).first
        else {
            return nil
        }

        let conflictLabel = DateFormat.dateLabel.string(
            from: dateConflict,
            todaystamp: todayService.todaystamp,
            ordinal: true
        )

        return
            "\(conflictLabel) is linked to a different trip."
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                titleSection
                detailsSection
                routineSection
            }
            .toolbar {
                cancelButton
                FormSaveButtonView(canSave: canSave, save: saveTrip)
                deleteTripButton
            }
            .navigationTitle("\(isNewTrip ? "Create" : "Edit") Trip")
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(accentColor.swiftUiColor)
        .task {
            var existingTripDatestamps =
                modelContext.getExistingTripDatestamps()

            if let sourceTrip {
                existingTripDatestamps = existingTripDatestamps.filter {
                    datestamp in
                    !sourceTrip.safePlanners.contains(where: {
                        $0.datestamp == datestamp
                    })
                }
            }

            self.existingTripDatestamps = existingTripDatestamps
        }

        // MARK: Blur the title field when another field is modified.

        .onChange(of: draftTrip.selectedDates) { _, _ in
            isTitleFocused = false
        }
        .onChange(of: draftTrip.excludeRoutines) { _, _ in
            isTitleFocused = false
        }
    }

    // MARK: - Toolbars

    @ToolbarContentBuilder
    private var cancelButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            CancelButtonView {
                dismiss()
            }
        }
    }

    @ToolbarContentBuilder
    private var deleteTripButton: some ToolbarContent {
        if let sourceTrip {
            ToolbarItem(placement: .bottomBar) {
                ActionButtonView(
                    label: "Delete Trip",
                    systemImage: "trash",
                    color: Color.red,
                    onTap: {
                        showDeleteConfirmation = true
                    }
                )
                .withConfirmation(
                    ConfirmationConfig.deleteTrip(trip: sourceTrip, delete: deleteTrip),
                    isPresented: $showDeleteConfirmation
                )
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }

    // MARK: - View Builders

    // MARK: Title

    private var titleSection: some View {
        FormTitleFieldView(
            text: $draftTrip.title,
            hasAutoFocused: $hasTitleAutoFocused,
            isFocused: $isTitleFocused
        )
        .textInputAutocapitalization(.words)
    }

    // MARK: Dates and Location

    private var detailsSection: some View {
        Section {
            datesField
            datePicker
            locationField
        }
        .listSectionSeparator(.hidden)
    }

    private var datesField: some View {
        FormLabelView(
            systemImageName: "calendar",
            value: datesLabel,
            detail: dayCountLabel,
            color: datesError != nil ? Color.red : nil,
            onTap: {
                if !showDatePicker {
                    isTitleFocused = false
                }

                withAnimation {
                    showDatePicker.toggle()
                }
            }
        )
        .listRowSeparator(showDatePicker ? .hidden : .visible)
    }

    @ViewBuilder
    private var datePicker: some View {
        if showDatePicker {
            VStack {
                DateRangePickerView(
                    selectedDates: $draftTrip.selectedDates
                )

                if let datesError {
                    Text(datesError)
                        .font(.footnote)
                        .foregroundStyle(Color.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .listRowInsets(.top, 0)
        }
    }

    private var locationField: some View {
        NavigationLink {
            LocationFormView(
                variant: .trip,
                initialLocation: draftTrip.location,
                settings: settings,
                saveSelection: { location in
                    draftTrip.location = location
                }
            )
        } label: {
            FormNavigationLinkView(
                iconConfig: IconConfig(
                    name: "mappin.and.ellipse",
                    primaryColor: draftTrip.location == nil
                        ? Color.secondary : accentColor.swiftUiColor,
                    secondaryColor: Color.label
                ),
                label: draftTrip.location?.name ?? "Home Location"
            )
        }
    }

    // MARK: Routines

    private var routineSection: some View {
        Section {
            Toggle(isOn: $draftTrip.excludeRoutines) {
                Label("Exclude Routines", systemImage: "repeat.badge.xmark")
                    .foregroundStyle(Color.label)
                    .imageScale(.medium)
            }
        }
    }

    // MARK: - Functions

    private func saveTrip() {
        let trip = modelContext.updateTrip(
            sourceTrip,
            with: draftTrip,
            plannerListService: plannerListService
        )

        onSave?(trip)
        dismiss()
    }

    private func deleteTrip() {
        dismiss()
        if let sourceTrip {
            modelContext.safeDelete(sourceTrip)

            // Re-search in case routine changes now match the search query.
            if plannerListService.activeQuery != nil {
                plannerListService.loadPlannerList()
            }
        }
    }
}
