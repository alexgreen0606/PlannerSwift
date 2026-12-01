//
//  RoutineRoot.swift
//  Planner
//
//  Created by Alex Green on 4/5/26.
//

import Foundation
import SwiftData
import SwiftDate
import SwiftUI

struct RoutineRootView: View {
    @Binding var routineCoverContext: Weekday?
    private let sortedItems: [RoutineEventItem]
    private let weekday: Weekday
    private let settings: Settings

    init(
        routineCoverContext: Binding<Weekday?>,
        sortedItems: [RoutineEventItem],
        weekday: Weekday,
        settings: Settings
    ) {
        self._routineCoverContext = routineCoverContext
        self.sortedItems = sortedItems
        self.weekday = weekday
        self.settings = settings

        self._listEngine = StateObject(
            wrappedValue: ListEngine<RoutineEventItem>(settings: settings)
        )
    }

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService

    @StateObject private var listEngine: ListEngine<RoutineEventItem>

    @State private var showTransferSheet = false
    @State private var routineEventSheetContext: RoutineEventSheetContext? = nil

    @Namespace private var namespace

    // MARK: - Body

    var body: some View {
        ToastRootView(listEngine: listEngine) {
            NavigationStack {
                ScrollViewReader { scrollProxy in
                    SortableTextfieldListView(
                        sortedItems: sortedItems,
                        itemsLabel: "\(weekday.label) Routine",
                        createItem: createItem,
                        moveItem: moveItem,
                        deleteItem: removeItemFromWeekday,
                        onCommitItem: handleItemChange,
                        onAdornmentClick: openItem,
                        tint: { _ in accentColor.swiftUiColor },
                        toggleConfig: itemToggleConfig,
                        leftAdornment: { _ in EmptyView() },
                        rightAdornment: timeAdornment,
                        bottomAdornment: weekdaysAdornment,
                        scrollProxy: scrollProxy,
                        namespace: namespace,
                        settings: settings
                    )
                    .safeAreaBar(edge: .bottom) {
                        actionToolbar(scrollProxy: scrollProxy)
                    }
                    .toolbar {
                        topLeadingToolbar
                        topTrailingToolbar
                    }
                    .navigationTitle("\(weekday.label) Routine")
                    .navigationSubtitle("Recurring Events")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }

            // MARK: Transfer Routine Events Form

            .sheet(isPresented: $showTransferSheet) {
                TransferRoutineEventsFormView(
                    sourceWeekday: weekday,
                    sourceSortedItems: sortedItems,
                    openRoutine: openRoutine
                )
                .navigationTransition(
                    .zoom(
                        sourceID: ListIds.TRANSFER_BUTTON,
                        in: namespace
                    )
                )
            }
            .environmentObject(listEngine)

            // MARK: Routine Event Form

            .sheet(item: $routineEventSheetContext) { context in
                RoutineEventFormView(
                    series: context.series,
                    sourceWeekday: weekday,
                    sourceSortedItems: sortedItems,
                    todaystamp: todayService.todaystamp,
                    openRoutine: openRoutine
                )
                .navigationTransition(
                    .zoom(
                        sourceID: context.id,
                        in: namespace
                    )
                )
            }
        }
    }

    // MARK: - Toolbars

    @ToolbarContentBuilder
    private var topLeadingToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if !listEngine.isSelectMode {
                BackButtonView()
            } else {
                CancelButtonView(cancel: listEngine.toggleSelectMode)
            }
        }
    }

    @ToolbarContentBuilder
    private var topTrailingToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if !listEngine.isSelectMode {
                RoutineActionMenuView(
                    sortedItems: sortedItems,
                    weekday: weekday
                )
            } else {
                SelectAllToggleView(visibleItems: sortedItems)
            }
        }
    }

    // MARK: - View Builders

    @ViewBuilder
    private func timeAdornment(item: RoutineEventItem) -> some View {
        if let time = item.time {
            Time(timeInRegion: DateInRegion(time, region: .UTC))
        }
    }

    @ViewBuilder
    private func weekdaysAdornment(item: RoutineEventItem) -> some View {
        let weekdays = item.weekdays

        if weekdays.count > 1 {
            WeekdaySpreadView(
                selected: weekdays,
                scale: 0.8,
                accentColor: Color.secondary
            )
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func actionToolbar(scrollProxy: ScrollViewProxy) -> some View {
        ListActionToolbarView<
            RoutineEventItem,
            SelectedRoutineEventActionsView
        >(
            keyboardAccessory: ListKeyboardAccessoryView(
                iconImageNames: ["info"],
                onIconTap: openFocusedItem
            ),
            selectedItemActions: SelectedRoutineEventActionsView(
                showTransferSheet: $showTransferSheet,
                weekday: weekday,
                namespace: namespace
            ),
            createItem: {
                createLowerItem(scrollProxy: scrollProxy)
            }
        )
    }

    // MARK: - Functions

    private func createItem(at index: Int) {
        listEngine.pendingFocusId = modelContext.createRoutineEventSeries(
            at: index,
            in: sortedItems,
            weekday: weekday,
            todaystamp: todayService.todaystamp
        )
    }

    private func createLowerItem(scrollProxy: ScrollViewProxy) {
        createItem(at: sortedItems.count)
        scrollProxy.scrollToBottomOfList()
    }

    private func moveItem(from: Int, to: Int) {
        modelContext.moveRoutineEventItem(
            from: from,
            to: to,
            sortedItems: sortedItems
        )
    }

    private func handleItemChange(_ item: RoutineEventItem) {
        modelContext.handleRoutineEventItemChange(item)
    }

    private func openFocusedItem(_: String) {
        if let focusedItem = listEngine.activeEditor?.item {
            openItem(focusedItem)
        }
    }

    private func openItem(_ item: RoutineEventItem) {
        listEngine.openSheet(for: item) {
            routineEventSheetContext = RoutineEventSheetContext(
                series: item.series
            )
        }
    }

    private func openRoutine(for weekday: Weekday) {
        routineCoverContext = weekday
    }

    private func itemToggleConfig(_ item: RoutineEventItem) -> ToggleConfig? {
        ToggleConfig(
            pendingIconConfig: IconConfig(
                name: "minus.circle",
                primaryColor: Color.red,
                secondaryColor: Color.tertiary
            ),
            completedIconConfig: IconConfig(name: ""),
            confirmation: ConfirmationConfig.removeRoutineEventFromWeekday(
                item: item,
                remove: {
                    removeItemFromWeekday(item)
                },
                delete: {
                    endItemEverywhere(item)
                }
            ),
            onClick: {
                if listEngine.isFocused {
                    listEngine.blur()
                }
            }
        )
    }

    /// Note: Also called when an item's title is cleared while editing.
    private func removeItemFromWeekday(_ item: RoutineEventItem) {
        modelContext.removeRoutineEventSeries(
            [item.series],
            from: weekday,
            todayStartOfDay: todayService.todayStartOfDay,
            ekEventStore: calendarService.ekEventStore
        )
    }

    private func endItemEverywhere(_ item: RoutineEventItem) {
        modelContext.endRoutineEventSeries(
            [item.series],
            todayStartOfDay: todayService.todayStartOfDay,
            ekEventStore: calendarService.ekEventStore
        )
    }
}

// MARK: - Sheet Context

private struct RoutineEventSheetContext: Identifiable {
    let series: RoutineEventSeries

    /// Matches the row's transition source (`RoutineEventItem.id`).
    var id: UUID {
        series.stableId
    }
}
