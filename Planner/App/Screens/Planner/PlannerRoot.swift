//
//  PlannerRoot.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import SwiftData
import SwiftDate
import SwiftUI
import SwiftUIIntrospect

/// Pages horizontally between planners, starting on `initialDatestamp`.
/// The header, leading toolbar, and bottom bar are shared and follow the day on screen; only the
/// pages' chips, lists, and trailing toolbars are swiped.
struct PlannerRootView: View {
    private let initialDatestamp: String
    private let settings: Settings
    private let onVisibleDatestampChange: ((String) -> Void)?

    init(
        initialDatestamp: String,
        settings: Settings,
        /// Called with the datestamp of the page on screen each time the user swipes to another day.
        onVisibleDatestampChange: ((String) -> Void)? = nil
    ) {
        self.initialDatestamp = initialDatestamp
        self.settings = settings
        self.onVisibleDatestampChange = onVisibleDatestampChange

        _currentPage = State(
            initialValue: PlannerPageView.CurrentPage(datestamp: initialDatestamp)
        )

        // Note: Shared by every page. Paging is disabled while it's editing or selecting, so its
        // state always belongs to the page on screen.
        self._plannerEngine = State(
            initialValue: ListEngine<PlannerItem>(
                toggleState: .completion(
                    modelContext: { [weak settings] in settings?.modelContext }
                ),
                settings: settings
            )
        )
    }

    @EnvironmentObject private var todayService: TodayService

    @AppStorage("accentColor") private var accentColor: AccentColor = .blue

    @State private var plannerEngine: ListEngine<PlannerItem>

    /// The page on screen. See `PlannerPagerView.Selection`.
    @State private var selection = PlannerPagerView.Selection()

    /// Day offsets of the pages allowed to load. Pages swiped past quickly never join, so they never
    /// load. Only grows near the page on screen (or at the day a slide is headed to), so a loaded page
    /// is never rebuilt by losing its place.
    @State private var loadedPages = PlannerPageView.LoadedPages()

    /// The page on screen and its pending command, observed by the pages.
    @State private var currentPage: PlannerPageView.CurrentPage

    /// Datestamps by day offset. Formatting a date is slow enough to matter when the pager re-renders.
    @State private var datestampCache = DatestampCache()
    @State private var showTransferSheet = false
    @State private var showPlannerDayAction = ShowPlannerDayAction()

    @Namespace private var namespace

    private var initialStartOfDay: DateInRegion {
        initialDatestamp.startOfDay(in: .gregorianLocal)
    }

    /// Day offset from `initialDatestamp` of the page on screen.
    private var currentOffset: Int {
        selection.offset
    }

    private var currentDatestamp: String {
        datestamp(for: currentOffset)
    }

    /// How long a page must stay on screen before it loads, and then before its neighbors load.
    private static let LOAD_DELAY: Duration = .milliseconds(200)
    private static let NEIGHBOR_LOAD_DELAY: Duration = .milliseconds(150)

    /// Day offsets that can be reached by swiping: every day from the today service's first planner
    /// to its last. Always includes the initial day.
    private var dayRange: ClosedRange<Int> {
        let lower = initialDatestamp.daysUntil(todayService.minDatestamp) ?? 0
        let upper = initialDatestamp.daysUntil(todayService.maxDatestamp) ?? 0
        return min(lower, 0)...max(upper, 0)
    }

    /// Days either side of the page on screen that keep their loaded state.
    private static let LOADED_RADIUS = 2

    private var isPagingDisabled: Bool {
        plannerEngine.isFocused
            || plannerEngine.isSelectMode
            || showsDemoChipStage
    }

    private var showsDemoChipStage: Bool {
        #if DEBUG
            DemoData.showsChipStage
        #else
            false
        #endif
    }

    // MARK: - Body

    var body: some View {
        ToastRootView(listEngine: plannerEngine) {
            NavigationStack {
                pager
                    // Note: A bar rather than part of the toolbar, so it sits within the pager's
                    // scroll edge effect along with the navigation bar.
                    .safeAreaBar(edge: .top) {
                        if !showsDemoChipStage {
                            PlannerWeekHeaderView(
                                datestamp: currentDatestamp,
                                minDatestamp: datestamp(for: dayRange.lowerBound),
                                maxDatestamp: datestamp(for: dayRange.upperBound),
                                isScrollDisabled: isPagingDisabled,
                                selectDay: slide(to:)
                            )
                        }
                    }
                    .safeAreaBar(edge: .bottom) {
                        if !showsDemoChipStage {
                            actionToolbar
                        }
                    }
                    .toolbar {
                        topLeadingToolbar
                    }
                    .navigationTitle(currentDatestamp.monthLabel(todaystamp: todayService.todaystamp))
                    .navigationBarTitleDisplayMode(.inline)
            }

            // MARK: Transfer Events Form

            .sheet(isPresented: $showTransferSheet) {
                // Note: Loads the day's planner for its time zone. Read-only, so this never creates one.
                PlannerLoaderView(
                    datestamp: currentDatestamp,
                    usesPlaceholder: true
                ) { planner in
                    TransferEventsFormView(
                        sourceStartOfDay: planner.startOfDay(settings: settings),
                        settings: settings
                    )
                }
                .navigationTransition(
                    .zoom(
                        sourceID: ListIds.TRANSFER_BUTTON,
                        in: namespace
                    )
                )
            }
            .environment(plannerEngine)
        }
        // Note: Outside the toast root, so the toasts it shows can slide to their day.
        .environment(\.showPlannerDay, stableShowPlannerDay)
    }

    // MARK: - Pager

    private var pager: some View {
        // Note: Equatable, so the list of every day is only rebuilt when the pager's own inputs
        // change, not each time this view updates (several times per swipe).
        PlannerPagerView(
            selection: selection,
            dayRange: dayRange,
            initialDatestamp: initialDatestamp,
            loadedPages: loadedPages,
            currentPage: currentPage,
            isPagingDisabled: isPagingDisabled,
            settings: settings,
            datestamp: datestamp(for:)
        )
        .equatable()
        // Note: Fills anywhere the pages don't reach (ex: while a page is still loading) with the
        // planner's background.
        .background(Color.appBackground.ignoresSafeArea())
        .task(id: currentOffset) {
            await scheduleLoading()
        }
        .onChange(of: currentOffset) { _, offset in
            currentPage.datestamp = datestamp(for: offset)

            // Note: Forgets pages far enough away to have been torn down, so they wait again if
            // swiped back to.
            loadedPages.keep(offset - Self.LOADED_RADIUS...offset + Self.LOADED_RADIUS)

            onVisibleDatestampChange?(datestamp(for: offset))
        }
    }

    // MARK: - Toolbars

    @ToolbarContentBuilder
    private var topLeadingToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if !plannerEngine.isSelectMode {
                BackButtonView()
            } else {
                CancelButtonView(cancel: plannerEngine.toggleSelectMode)
            }
        }
    }

    // MARK: - View Builders

    private var actionToolbar: some View {
        var icons = ["info"]

        // Flagging is Planner-only data. Calendar events don't support it.
        if plannerEngine.activeEditor?.item.supportsFlagging == true {
            icons.append(
                plannerEngine.activeEditor?.draft?.isFlagged == true
                    ? "flag.fill" : "flag"
            )
        }

        return ListActionToolbarView<
            PlannerItem,
            SelectedEventActionsView
        >(
            keyboardAccessory: ListKeyboardAccessoryView(
                iconImageNames: icons,
                onIconTap: handleToolbarTap
            ),
            leadingAccessory: todayButton,
            selectedItemActions: SelectedEventActionsView(
                showTransferSheet: $showTransferSheet,
                namespace: namespace
            ),
            createItem: {
                send(.createItemAtBottom)
            }
        )
    }

    /// Slides back to today's planner. Hidden while today is on screen.
    private var todayButton: AnyView? {
        let todaystamp = todayService.todaystamp
        guard currentDatestamp != todaystamp else { return nil }

        return AnyView(
            GlassIconButtonView(
                systemImageName: todaystamp.calendarSymbolName,
                onTap: { slide(to: todaystamp) }
            )
            .foregroundStyle(accentColor.swiftUiColor)
        )
    }

    // MARK: - Functions

    private func send(_ action: PlannerPageView.Command.Action) {
        // Note: Loads the page on screen right away if it's still waiting, so the command runs.
        loadedPages.insert(currentOffset)
        currentPage.command = PlannerPageView.Command(action: action)
    }

    /// The same closure every time, like `ToastRootView`'s `showToast`. A new one would count as a
    /// changed environment value and update every view reading it each time this view re-renders.
    private var stableShowPlannerDay: (String) -> Void {
        if let action = showPlannerDayAction.action {
            return action
        }

        // Note: Captures a copy of this view, which is fine: its state lives outside the copy.
        let action: (String) -> Void = { datestamp in
            slide(to: datestamp)
        }

        showPlannerDayAction.action = action
        return action
    }

    /// Slides the pager to a day, if it's in range and paging is allowed.
    private func slide(to datestamp: String) {
        guard !isPagingDisabled,
            let offset = initialDatestamp.daysUntil(datestamp),
            dayRange.contains(offset),
            offset != currentOffset
        else { return }

        // Note: Loads the tapped day right away, so it builds while the pager slides to it.
        loadedPages.insert(offset)

        withAnimation {
            selection.offset = offset
        }
    }

    private func handleToolbarTap(icon: String) {
        if let activeEditor = plannerEngine.activeEditor {
            switch icon {
            case "info":
                send(.openItem(activeEditor.item))
            case "flag", "flag.fill":
                activeEditor.draft?.isFlagged.toggle()
            default:
                break
            }
        }
    }

    // MARK: - Paging

    /// Loads the page on screen once it has stayed for `LOAD_DELAY`, then its neighbors.
    /// Cancelled (by the task's ID changing) as soon as the user swipes to another day.
    private func scheduleLoading() async {
        let center = currentOffset

        if !loadedPages.offsets.contains(center) {
            try? await Task.sleep(for: Self.LOAD_DELAY)
            guard !Task.isCancelled else { return }

            loadedPages.insert(center)
        }

        let neighbors: Set<Int> = [center - 1, center + 1]
        guard !neighbors.isSubset(of: loadedPages.offsets) else { return }

        try? await Task.sleep(for: Self.NEIGHBOR_LOAD_DELAY)
        guard !Task.isCancelled else { return }

        loadedPages.formUnion(neighbors)
    }

    private func datestamp(for offset: Int) -> String {
        guard offset != 0 else { return initialDatestamp }

        return datestampCache.datestamp(for: offset) {
            initialStartOfDay
                .dateByAdding(offset, .day)
                .datestamp
        }
    }
}

// MARK: - Show Planner Day Action

/// Holds the `showPlannerDay` closure, so it's created once per planner.
private final class ShowPlannerDayAction {
    var action: ((String) -> Void)?
}

// MARK: - Pager View

/// Pages horizontally between every day in `dayRange`.
///
/// Its own Equatable view, so building the list of every day (thousands of pages) only happens when
/// these inputs change. The day on screen and the loaded pages change while swiping, so they're
/// observed rather than compared.
///
/// Note: The bars are always solid. The pages extend under them, so the tab view's own scroll edge
/// effect always shows behind the bars. (The bars can't follow any one day's list, since the lists
/// are nested in the tab view.) Each page gets the bars' insets back, so its content still starts
/// below the header and scrolls under both bars.
private struct PlannerPagerView: View {
    let selection: Selection
    let dayRange: ClosedRange<Int>
    /// Compared in place of `datestamp`, which only maps offsets from this day.
    let initialDatestamp: String
    let loadedPages: PlannerPageView.LoadedPages
    let currentPage: PlannerPageView.CurrentPage
    let isPagingDisabled: Bool
    let settings: Settings
    let datestamp: (Int) -> String

    /// The bottom of the tab view on screen.
    @State private var pagerMaxY: CGFloat = 0

    /// The page on screen, as a day offset from the pager's initial day.
    @Observable
    final class Selection {
        var offset = 0
    }

    var body: some View {
        GeometryReader { geometry in
            let topInset = geometry.safeAreaInsets.top

            // Note: Everything the tab view extends under at the bottom: the bottom bar, and the
            // keyboard when it's open. Measured between the frames, since the tab view ignores it.
            let bottomInset = max(0, pagerMaxY - geometry.frame(in: .global).maxY)

            // Note: Bound here rather than passed in. SwiftUI tracks any binding a view holds, so the
            // body (and every page) would rebuild each time the day on screen changes.
            TabView(selection: Bindable(selection).offset) {
                ForEach(dayRange, id: \.self) { offset in
                    PlannerPageView(
                        datestamp: datestamp(offset),
                        offset: offset,
                        loadedPages: loadedPages,
                        currentPage: currentPage,
                        settings: settings
                    )
                    .equatable()
                    .safeAreaPadding(.top, topInset)
                    .safeAreaPadding(.bottom, bottomInset)
                    .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).maxY
            } action: { maxY in
                pagerMaxY = maxY
            }
            // Note: Includes the keyboard, so the pages keep their full height and each day's list
            // scrolls under the keyboard (via `bottomInset`) instead of shrinking above it.
            .ignoresSafeArea(edges: .vertical)
            // Note: `.scrollDisabled` doesn't stop a page-style tab view from paging, so this disables
            // its collection view directly. Keeps an edit or selection on the page it started on.
            .introspect(.tabView(style: .page), on: .iOS(.v26, .v27)) { collectionView in
                collectionView.isScrollEnabled = !isPagingDisabled
            }
        }
    }
}

// Note: `datestamp` is left out. It only maps offsets from `initialDatestamp`, which is compared.
extension PlannerPagerView: Equatable {
    nonisolated static func == (lhs: PlannerPagerView, rhs: PlannerPagerView) -> Bool {
        MainActor.assumeIsolated {
            lhs.selection === rhs.selection
                && lhs.dayRange == rhs.dayRange
                && lhs.initialDatestamp == rhs.initialDatestamp
                && lhs.loadedPages === rhs.loadedPages
                && lhs.currentPage === rhs.currentPage
                && lhs.isPagingDisabled == rhs.isPagingDisabled
                && lhs.settings === rhs.settings
        }
    }
}

// MARK: - Datestamp Cache

private final class DatestampCache {
    private var datestamps: [Int: String] = [:]

    func datestamp(for offset: Int, make: () -> String) -> String {
        if let datestamp = datestamps[offset] {
            return datestamp
        }

        let datestamp = make()
        datestamps[offset] = datestamp
        return datestamp
    }
}
