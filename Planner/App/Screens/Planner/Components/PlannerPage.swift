//
//  PlannerPage.swift
//  Planner
//
//  Created by Alex Green on 12/11/26.
//

import SwiftData
import SwiftDate
import SwiftUI

/// One swipeable day of the planner: its chips and list.
/// The header and toolbars are shared across days and live in `PlannerRootView`.
///
/// Shows only the background until its day is first allowed to load (see `LoadedPages`), so days
/// swiped past quickly never load. Once loaded, it stays loaded.
///
/// Each page declares its own trailing toolbar, shown only while it's the page on screen (see
/// `CurrentPageToolbar`).
///
/// Requires a `ListEngine<PlannerItem>` in the environment.
struct PlannerPageView: View {
    private let datestamp: String
    private let offset: Int
    private let loadedPages: LoadedPages
    private let loadFlag: LoadedPages.Flag
    private let currentPage: CurrentPage
    private let settings: Settings

    init(
        datestamp: String,
        /// The page's day offset in the pager.
        offset: Int,
        loadedPages: LoadedPages,
        currentPage: CurrentPage,
        settings: Settings
    ) {
        self.datestamp = datestamp
        self.offset = offset
        self.loadedPages = loadedPages
        self.loadFlag = loadedPages.flag(for: offset)
        self.currentPage = currentPage
        self.settings = settings
    }

    @State private var isLoaded = false

    private var shouldLoad: Bool {
        loadFlag.isAllowed
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            Color.appBackground
                .ignoresSafeArea()

            // Note: Also checks `shouldLoad` directly. The tab view builds pages ahead of time, so a
            // page can be allowed to load while off screen, where `onChange` doesn't run.
            if isLoaded || shouldLoad {
                // Note: Days without a stored planner show a placeholder. The planner is created on
                // the first edit that needs one (see `ModelContext.savedPlanner`).
                PlannerContextLoaderView(
                    datestamp: datestamp,
                    usesPlaceholder: true,
                    // Note: The day the planner opened on shows right away. Others load in the
                    // background, since they're built while swiping.
                    loadsImmediately: offset == 0,
                    settings: settings
                ) { plannerContext in
                    PlannerPageContentView(
                        planner: plannerContext.planner,
                        itemContext: plannerContext.itemContext,
                        currentPage: currentPage,
                        settings: settings
                    )
                    .id(datestamp)
                }
            }
        }
        // Note: Keeps the page loaded once it has loaded, even if `shouldLoad` turns false again.
        .onChange(of: shouldLoad, initial: true) { _, shouldLoad in
            if shouldLoad {
                isLoaded = true
            }
        }
    }
}

// MARK: - Equatable

// Note: Lets the pager skip rebuilding pages when the day turns (use with `.equatable()`). Rebuilding
// a page rebuilds its whole list.
extension PlannerPageView: Equatable {
    nonisolated static func == (lhs: PlannerPageView, rhs: PlannerPageView) -> Bool {
        MainActor.assumeIsolated {
            lhs.datestamp == rhs.datestamp
                && lhs.offset == rhs.offset
                && lhs.loadedPages === rhs.loadedPages
                && lhs.currentPage === rhs.currentPage
                && lhs.settings === rhs.settings
        }
    }
}

// MARK: - Current Page

extension PlannerPageView {
    /// Which page is on screen, and the toolbar command waiting for it.
    ///
    /// Observed rather than passed as plain values, so turning the day only re-runs the small
    /// modifier that reads it (`CurrentPageEvents`), not every page's list.
    @Observable
    final class CurrentPage {
        var datestamp: String
        var command: Command?

        init(datestamp: String) {
            self.datestamp = datestamp
        }
    }
}

// MARK: - Loaded Pages

extension PlannerPageView {
    /// Day offsets of the pages allowed to load. See `PlannerRootView.scheduleLoading`.
    ///
    /// Each page observes only its own `Flag`, so loading a page re-runs just that page: not the
    /// pager's list of every day, and not the other built pages (whose loaders would all re-run).
    final class LoadedPages {
        private(set) var offsets: Set<Int> = [0]

        /// Flags handed out to pages, by offset. Never removed, so a page always keeps the flag the
        /// next change reaches.
        private var flags: [Int: Flag] = [:]

        @Observable
        final class Flag {
            fileprivate(set) var isAllowed: Bool

            fileprivate init(isAllowed: Bool) {
                self.isAllowed = isAllowed
            }
        }

        func flag(for offset: Int) -> Flag {
            if let flag = flags[offset] {
                return flag
            }

            let flag = Flag(isAllowed: offsets.contains(offset))
            flags[offset] = flag
            return flag
        }

        func insert(_ offset: Int) {
            update(offsets.union([offset]))
        }

        func formUnion(_ newOffsets: Set<Int>) {
            update(offsets.union(newOffsets))
        }

        /// Forgets every page outside the window.
        func keep(_ window: ClosedRange<Int>) {
            update(offsets.filter(window.contains))
        }

        // Note: Only writes the flags that change, since each write re-runs its page.
        private func update(_ newOffsets: Set<Int>) {
            for offset in offsets.symmetricDifference(newOffsets) {
                flags[offset]?.isAllowed = newOffsets.contains(offset)
            }

            offsets = newOffsets
        }
    }
}

// MARK: - Command

extension PlannerPageView {
    /// An action from the shared toolbars, carried out by the page on screen.
    struct Command: Equatable {
        enum Action {
            case createItemAtBottom
            case openItem(PlannerItem)
        }

        let id = UUID()
        let action: Action

        static func == (lhs: Command, rhs: Command) -> Bool {
            lhs.id == rhs.id
        }
    }
}

// MARK: - Content

private struct PlannerPageContentView: View {
    let planner: Planner
    let itemContext: PlannerItemContext
    let currentPage: PlannerPageView.CurrentPage
    let settings: Settings

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var todayService: TodayService
    @Environment(ListEngine<PlannerItem>.self) private var plannerEngine

    @State private var eventSheetContext: EventSheetContext?
    @State private var showLocationSheet = false

    // Note: Each page has its own namespace, since neighboring pages reuse transition IDs (ex: chips).
    @Namespace private var namespace

    private var startOfDay: DateInRegion {
        planner.startOfDay(settings: settings)
    }

    private var sortedListItems: [PlannerItem] {
        itemContext.sortedListItems
    }

    private var sortedPendingListItems: [PlannerItem] {
        sortedListItems.filter(plannerEngine.isItemInPendingList)
    }

    private var sortedCompleteListItems: [PlannerItem] {
        sortedListItems.filter(plannerEngine.isItemInCompletedList)
    }

    /// The items select-all and the action menu act on.
    private var visibleItems: [PlannerItem] {
        let listItems = planner.showCompleted ? sortedListItems : sortedPendingListItems
        return listItems + itemContext.sortedChipItems
    }

    // MARK: - Body

    var body: some View {
        ScrollViewReader { scrollProxy in
            contents(scrollProxy: scrollProxy)
                .modifier(
                    CurrentPageEvents(
                        currentPage: currentPage,
                        datestamp: planner.datestamp,
                        onCommand: { command in
                            handle(command, scrollProxy: scrollProxy)
                        }
                    )
                )
        }
        .modifier(
            CurrentPageToolbar(
                currentPage: currentPage,
                datestamp: planner.datestamp
            ) {
                trailingToolbar
            }
        )

        // MARK: Event Form

        .eventFormSheet(
            context: $eventSheetContext,
            planner: planner,
            settings: settings,
            namespace: namespace
        )
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var trailingToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if !plannerEngine.isSelectMode {
                PlannerActionMenuView(
                    planner: planner,
                    plannerItems: sortedListItems,
                    hasVisibleEvents: !visibleItems.isEmpty,
                    editLocation: { showLocationSheet = true }
                )
            } else {
                SelectAllToggleView(visibleItems: visibleItems)
            }
        }
    }

    // MARK: - View Builders

    @ViewBuilder
    private func contents(scrollProxy: ScrollViewProxy) -> some View {
        #if DEBUG
            if DemoData.showsChipStage {
                DemoChipStageView(
                    showLocationSheet: $showLocationSheet,
                    planner: planner,
                    sortedBirthdayItems: itemContext.sortedBirthdayItems,
                    settings: settings,
                    namespace: namespace
                )
            } else {
                list(scrollProxy: scrollProxy)
            }
        #else
            list(scrollProxy: scrollProxy)
        #endif
    }

    private func list(scrollProxy: ScrollViewProxy) -> some View {
        PlannerContentsListView(
            showLocationSheet: $showLocationSheet,
            planner: planner,
            startOfDay: startOfDay,
            plannerLocation: planner.location(settings: settings),
            sortedListItems: sortedListItems,
            sortedPendingListItems: sortedPendingListItems,
            sortedCompleteListItems: sortedCompleteListItems,
            sortedChipItems: itemContext.sortedChipItems,
            sortedBirthdayItems: itemContext.sortedBirthdayItems,
            showCompleted: planner.showCompleted,
            scrollProxy: scrollProxy,
            settings: settings,
            namespace: namespace,
            createItem: createItem,
            openItem: openItem
        )
    }

    // MARK: - Functions

    private func handle(
        _ command: PlannerPageView.Command,
        scrollProxy: ScrollViewProxy
    ) {
        switch command.action {
        case .createItemAtBottom:
            createLowerItem(scrollProxy: scrollProxy)
        case .openItem(let item):
            openItem(item)
        }
    }

    private func createItem(at index: Int) {
        plannerEngine.pendingFocusId = modelContext.createPlannerItem(
            at: index,
            in: sortedListItems,
            startOfDay: startOfDay,
            todaystamp: todayService.todaystamp
        )
    }

    private func createLowerItem(scrollProxy: ScrollViewProxy) {
        let targetIndex = getInsertionIndex(
            pendingIndex: sortedPendingListItems.count,
            sortedPendingItems: sortedPendingListItems,
            sortedItems: sortedListItems
        )

        createItem(at: targetIndex)
        scrollProxy.scrollToBottomOfList()
    }

    private func openItem(_ item: PlannerItem) {
        plannerEngine.openSheet(for: item) {
            eventSheetContext = EventSheetContext(
                item: item,
                planner: planner,
                ekEventStore: calendarService.ekEventStore,
                settings: settings
            )
        }
    }
}

// MARK: - Current Page Events

/// Hands the page on screen the commands sent from the shared bottom bar.
private struct CurrentPageEvents: ViewModifier {
    let currentPage: PlannerPageView.CurrentPage
    let datestamp: String
    let onCommand: (PlannerPageView.Command) -> Void

    private var isCurrent: Bool {
        currentPage.datestamp == datestamp
    }

    func body(content: Content) -> some View {
        content
            // Note: Initial, so a command sent before the page loaded runs once it does.
            .onChange(of: isCurrent ? currentPage.command : nil, initial: true) { _, command in
                guard let command else { return }

                currentPage.command = nil
                onCommand(command)
            }
    }
}

// MARK: - Current Page Toolbar

/// Adds the page's toolbar items only while it's the page on screen.
///
/// Note: The pager mostly passes up just the selected page's toolbar, but a neighbor that loads while
/// off screen still adds its items. A modifier, so turning the day only re-runs this, not the page.
private struct CurrentPageToolbar<Items: ToolbarContent>: ViewModifier {
    let currentPage: PlannerPageView.CurrentPage
    let datestamp: String
    @ToolbarContentBuilder let items: () -> Items

    func body(content: Content) -> some View {
        content
            .toolbar {
                if currentPage.datestamp == datestamp {
                    items()
                }
            }
    }
}
