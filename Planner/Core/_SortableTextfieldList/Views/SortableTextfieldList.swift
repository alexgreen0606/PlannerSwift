//
//  SortableTextfieldList.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import SwiftUI

/// Renders any `ListItem`. Items don't need to be
/// SwiftData models, so a single list can mix data from multiple sources (ex: Planner events and
/// EventKit events) without copying it into SwiftData.
///
/// Requires a `ListEngine<Item>` in the environment.
struct SortableTextfieldListView<
    Item: ListItem,
    FloatingInfo: View,
    PendingHeader: View,
    CompletedHeader: View,
    LeftAdornment: View,
    RightAdornment: View,
    BottomAdornment: View
>: View {
    private let sortedItems: [Item]
    private let itemsLabel: String
    private let floatingInfo: FloatingInfo?
    private let pendingHeader: PendingHeader?
    private let completedHeader: CompletedHeader?
    private let hideToggles: Bool
    private let createItem: (Int) -> Void
    private let moveItem: (Int, Int) -> Void
    private let deleteItem: (Item) -> Void
    private let onCommitItem: ((Item) -> Void)?
    private let onAdornmentClick: ((Item) -> Void)?

    private let sortedPendingItems: [Item]

    private let sortedCompletedItems: [Item]
    private let showCompleted: Bool
    private let completedFooter: String?

    private let tint: (Item) -> Color
    private let toggleConfig: (Item) -> ToggleConfig?
    private let leftAdornment: (Item) -> LeftAdornment
    private let rightAdornment: (Item) -> RightAdornment
    private let bottomAdornment: (Item) -> BottomAdornment

    private let scrollProxy: ScrollViewProxy
    private let namespace: Namespace.ID?
    private let settings: Settings

    /// - Parameters:
    ///   - deleteItem: Called when an item's title is cleared while editing.
    ///   - onCommitItem: Called after the item's draft has been committed to it. Use this to persist
    ///     changes the draft can't save on its own (ex: saving an `EKEvent` to its store).
    init(
        sortedItems: [Item],
        itemsLabel: String = "Items",
        floatingInfo: FloatingInfo? = EmptyView(),
        pendingHeader: PendingHeader? = EmptyView(),
        completedHeader: CompletedHeader? = EmptyView(),
        hideToggles: Bool = false,
        createItem: @escaping (Int) -> Void,
        moveItem: @escaping (Int, Int) -> Void,
        deleteItem: @escaping (Item) -> Void,
        onCommitItem: ((Item) -> Void)? = nil,
        onAdornmentClick: ((Item) -> Void)? = nil,
        sortedPendingItems: [Item]? = nil,
        sortedCompletedItems: [Item] = [],
        showCompleted: Bool = false,
        completedFooter: String? = nil,
        tint: @escaping (Item) -> Color,
        toggleConfig: @escaping (Item) -> ToggleConfig? = { _ in nil },
        @ViewBuilder leftAdornment: @escaping (Item) -> LeftAdornment,
        @ViewBuilder rightAdornment: @escaping (Item) -> RightAdornment,
        @ViewBuilder bottomAdornment: @escaping (Item) -> BottomAdornment,
        scrollProxy: ScrollViewProxy,
        namespace: Namespace.ID? = nil,
        settings: Settings
    ) {
        self.sortedItems = sortedItems
        self.itemsLabel = itemsLabel
        self.floatingInfo = floatingInfo
        self.pendingHeader = pendingHeader
        self.completedHeader = completedHeader
        self.hideToggles = hideToggles
        self.createItem = createItem
        self.moveItem = moveItem
        self.deleteItem = deleteItem
        self.onCommitItem = onCommitItem
        self.onAdornmentClick = onAdornmentClick
        self.sortedPendingItems = sortedPendingItems ?? sortedItems
        self.sortedCompletedItems = sortedCompletedItems
        self.showCompleted = showCompleted
        self.completedFooter = completedFooter
        self.tint = tint
        self.toggleConfig = toggleConfig
        self.leftAdornment = leftAdornment
        self.rightAdornment = rightAdornment
        self.bottomAdornment = bottomAdornment
        self.scrollProxy = scrollProxy
        self.namespace = namespace
        self.settings = settings
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(ListEngine<Item>.self) private var listEngine

    private var emptyPendingLabel: LocalizedStringKey {
        "No \(!sortedCompletedItems.isEmpty ? "more " : "")\(itemsLabel.lowercased())"
    }

    private var completedHeaderText: String {
        "Completed \(itemsLabel)"
    }

    private var emptyCompletedLabel: LocalizedStringKey {
        "No completed \(itemsLabel.lowercased())"
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            if #available(iOS 27, *) {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        pendingSection
                        completedSection
                    }
                    .reorderContainer(
                        for: Item.self,
                        move: handleRowReorder
                    )
                }
                .background(Color.appBackground.edgesIgnoringSafeArea(.all))
            } else {
                List {
                    pendingSection
                        .discreetListItem()
                        .listSectionSeparator(.hidden)
                        .listSectionMargins(.top, 0)

                    completedSection
                        .discreetListItem()
                }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, 0)
                .background(Color.appBackground.edgesIgnoringSafeArea(.all))
            }
        }
        .safeAreaInset(edge: .top) {
            floatingInfoView
        }
        .overlay {
            if sortedPendingItems.isEmpty, !showCompleted {
                EmptyLabel(emptyPendingLabel)
                    .transition(.opacity)
            }
        }

        // MARK: Blur the textfield when the list disappears (deletes empty items).
        .onDisappear {
            listEngine.blur()
        }

        // MARK: Blur the textfield when the app exits focus (deletes empty items).
        .onChange(of: scenePhase) { _, _ in
            if scenePhase == .inactive {
                listEngine.blur()
            }
        }

        // MARK: Slide to checked items when the user marks them visible.
        .withScrollTrigger(
            scrollProxy: scrollProxy,
            trigger: showCompleted,
            id: ListIds.COMPLETED_ITEMS,
            disabled: !showCompleted
        )
    }

    // MARK: - View Builders

    @ViewBuilder
    private var floatingInfoView: some View {
        floatingInfo
            .padding(.horizontal)
            .padding(.top, 8)
            .padding(.bottom, -(ListLayout.SEPARATOR_HEIGHT / 2))
    }

    @ViewBuilder
    private var pendingSection: some View {
        Section {
            SeparatorView(settings: settings) {
                if !listEngine.isSelectMode {
                    attemptCreateItem(at: 0, in: .pending)
                }
            }
            .listRowInsets(EdgeInsets())
            .discreetListItem()

            let pendingIndices = indicesById(sortedPendingItems)

            let items = ForEach(sortedPendingItems, id: \.id) { item in
                RowView(
                    item: item,
                    index: pendingIndices[item.id] ?? 0,
                    hideToggle: hideToggles,
                    tint: tint(item),
                    customToggleConfig: toggleConfig(item),
                    leftAdornment: leftAdornment(item),
                    rightAdornment: rightAdornment(item),
                    bottomAdornment: bottomAdornment(item),
                    showCompleted: showCompleted,
                    namespace: namespace,
                    settings: settings,
                    listEngine: listEngine,
                    createItem: { index in
                        attemptCreateItem(at: index, in: .pending)
                    },
                    deleteItem: deleteItem,
                    onCommit: onCommitItem,
                    onAdornmentClick: onAdornmentClick
                )
            }

            if #available(iOS 27, *) {
                items.reorderable()
            } else {
                items.onMove(perform: handleRowMove)
            }

            SeparatorView(settings: settings) {
                if !listEngine.isSelectMode {
                    attemptCreateItem(at: sortedPendingItems.count, in: .pending)
                }
            }
            .id(ListIds.PENDING_ITEMS)
            .listRowInsets(EdgeInsets())
            .discreetListItem()

            if sortedPendingItems.isEmpty && showCompleted {
                EmptyLabel(emptyPendingLabel)
                    .transition(.opacity)
                    .frame(maxWidth: .infinity)
                    .frame(height: ListLayout.EMPTY_LABEL_HEIGHT)
                    .discreetListItem()
            }
        } header: {
            if #available(iOS 27, *) {
                pendingHeader
                    .padding(.horizontal)
            } else {
                pendingHeader
                    .listRowInsets(.vertical, 0)
            }
        } footer: {
            if #available(iOS 27, *), showCompleted {
                Color.clear.frame(height: 32)
            }
        }
    }

    @ViewBuilder
    private var completedSection: some View {
        if showCompleted {
            Section {
                let completedIndices = indicesById(sortedCompletedItems)

                ForEach(sortedCompletedItems, id: \.id) { item in
                    RowView(
                        item: item,
                        index: completedIndices[item.id] ?? 0,
                        hideToggle: hideToggles,
                        tint: tint(item),
                        customToggleConfig: toggleConfig(item),
                        leftAdornment: leftAdornment(item),
                        rightAdornment: rightAdornment(item),
                        bottomAdornment: bottomAdornment(item),
                        showCompleted: showCompleted,
                        namespace: namespace,
                        settings: settings,
                        listEngine: listEngine,
                        createItem: { index in
                            attemptCreateItem(at: index, in: .completed)
                        },
                        deleteItem: deleteItem,
                        onCommit: onCommitItem,
                        onAdornmentClick: onAdornmentClick
                    )
                }

                SeparatorView(settings: settings)

                if sortedCompletedItems.isEmpty {
                    EmptyLabel(emptyCompletedLabel)
                        .transition(.opacity)
                        .frame(maxWidth: .infinity)
                        .frame(height: ListLayout.EMPTY_LABEL_HEIGHT)
                        .discreetListItem()
                }
            } header: {
                if #available(iOS 27, *) {
                    completedHeaderView
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                } else {
                    completedHeaderView
                }
            } footer: {
                if let completedFooter, !sortedCompletedItems.isEmpty {
                    Text(completedFooter)
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                }
            }
            .id(ListIds.COMPLETED_ITEMS)
        }
    }

    @ViewBuilder
    private var completedHeaderView: some View {
        VStack(alignment: .leading) {
            Text(completedHeaderText)
                .font(
                    .system(
                        size: 16,
                        weight: .bold,
                        design: .rounded
                    )
                )
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            completedHeader
        }
    }

    // MARK: - Functions

    private func handleRowMove(
        from sources: IndexSet,
        to destination: Int
    ) {
        guard let sourceIndex = sources.first, sourceIndex != destination else {
            return
        }

        let insertionIndex = getInsertionIndex(
            pendingIndex: destination,
            sortedPendingItems: sortedPendingItems,
            sortedItems: sortedItems
        )

        moveItem(sourceIndex, insertionIndex)
    }

    @available(iOS 27, *)
    private func handleRowReorder(
        _ difference: ReorderDifference<
            Item.ID,
            ReorderableSingleCollectionIdentifier
        >
    ) {
        guard
            let sourceId = difference.sources.first,
            let sourceIndex = sortedPendingItems.firstIndex(
                where: { $0.id == sourceId }
            )
        else { return }

        let destinationIndex: Int

        switch difference.destination.position {
        case .before(let value):
            guard
                let index = sortedPendingItems.firstIndex(where: {
                    $0.id == value
                })
            else { return }

            destinationIndex = index

        case .end:
            destinationIndex = sortedPendingItems.endIndex
        }

        let insertionIndex = getInsertionIndex(
            pendingIndex: destinationIndex,
            sortedPendingItems: sortedPendingItems,
            sortedItems: sortedItems
        )

        moveItem(sourceIndex, insertionIndex)
    }

    /// - Parameter index: The new item's index within `section`.
    private func attemptCreateItem(at index: Int, in section: ListSection) {
        let sectionItems =
            section == .pending ? sortedPendingItems : sortedCompletedItems

        guard canCreateItem(at: index, in: sectionItems) else {
            return
        }

        // Note: Works for either section, since it places the item between its section neighbors.
        let insertionIndex = getInsertionIndex(
            pendingIndex: index,
            sortedPendingItems: sectionItems,
            sortedItems: sortedItems
        )

        // The new item stays in this section until its editing ends.
        listEngine.createItem(in: section) {
            createItem(insertionIndex)
        }
    }

    /// Maps each item to its index, so rows look up their index in O(1).
    private func indicesById(_ items: [Item]) -> [Item.ID: Int] {
        Dictionary(
            items.enumerated().map { ($1.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }
}

// MARK: - Helpers

@MainActor
private func canCreateItem<Item: ListItem>(
    at index: Int,
    in sortedItems: [Item]
) -> Bool {
    if index > 0,
        sortedItems[index - 1].title.isEmpty
    {
        // Upper neighbor is empty. Don't create it.
        return false
    }

    if index < sortedItems.count,
        sortedItems[index].title.isEmpty
    {
        // Lower neighbor is empty. Don't create it.
        return false
    }

    return true
}
