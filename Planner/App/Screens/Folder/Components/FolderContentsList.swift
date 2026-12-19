//
//  FolderContentsList.swift
//  Planner
//
//  Created by Alex Green on 3/10/26.
//

import SwiftData
import SwiftUI

struct FolderContentsListView: View {
    let folder: ChecklistItem
    let sortedItems: [ChecklistItem]
    let namespace: Namespace.ID
    let openItem: (ChecklistItem, ChecklistItem) -> Void

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @Environment(\.modelContext) private var modelContext
    @Environment(ListEngine<ChecklistItem>.self) private var itemSelectEngine

    private var isSelectMode: Bool {
        itemSelectEngine.isSelectMode
    }

    /// The row tapped to open an item, highlighted until this list is back on screen.
    /// Kept apart from the engine, so opening an item never selects it.
    @State private var openedItemIds: Set<ChecklistItem.ID> = []

    /// The engine's selection while selecting. Otherwise the opened row, which `List` highlights.
    private var selection: Binding<Set<ChecklistItem.ID>> {
        Binding(
            get: {
                isSelectMode ? itemSelectEngine.selectedItemIds : openedItemIds
            },
            set: { ids in
                if isSelectMode {
                    itemSelectEngine.setSelection(ids, from: sortedItems)
                } else {
                    openedItemIds = ids
                }
            }
        )
    }

    // MARK: - Body

    var body: some View {
        List(selection: selection) {
            ForEach(
                sortedItems,
                id: \.stableId,
                content: row
            )
            .onMove(perform: moveItem)
            .moveDisabled(isSelectMode)
        }
        .environment(
            \.editMode,
            .constant(isSelectMode ? .active : .inactive)
        )
        .safeAreaBar(edge: .top) {
            valueSpread
        }
        // Note: Fades out the opened row's highlight on returning, like a native table view.
        .onAppear {
            withAnimation {
                openedItemIds = []
            }
        }
        .onChange(of: isSelectMode) { _, _ in
            openedItemIds = []
        }
    }

    // MARK: - View Builders

    private var valueSpread: some View {
        ChecklistItemFinanceView(item: folder)
    }

    @ViewBuilder
    private func row(for item: ChecklistItem) -> some View {
        Group {
            if item.type == .folder {
                NavigationLink(value: item) {
                    rowContent(for: item)
                }
            } else {
                Button {
                    // Rows stay buttons in edit mode, so selection taps must not open the item.
                    guard !isSelectMode else { return }
                    openItem(item, folder)

                    // Note: The checklist opens as a cover, which doesn't re-run `onAppear` when
                    // dismissed, so its row isn't left highlighted.
                    openedItemIds = []
                } label: {
                    rowContent(for: item)
                }
                .tint(Color.label)
            }
        }
        .badge(pendingCount(of: item))
        .tag(item.id)
        .id(item.stableId)
        .matchedTransitionSource(
            id: item.stableId,
            in: namespace
        )
    }

    @ViewBuilder
    private func rowContent(for item: ChecklistItem) -> some View {
        if item.financeVariant != ChecklistItemFinanceVariant.none {
            LabeledContent {
                ChecklistItemValueView(item: item)
            } label: {
                label(for: item)
            }
        } else {
            label(for: item)
        }
    }

    private func label(for item: ChecklistItem) -> some View {
        Label {
            Text(item.title)
        } icon: {
            Image(systemName: item.type.systemImageName)
                .foregroundStyle(item.color.swiftUIColor(accentColor: accentColor))
        }
    }

    // MARK: - Functions

    /// Zero hides the badge. Finance items show their value instead.
    private func pendingCount(of item: ChecklistItem) -> Int {
        guard
            item.type == .checklist,
            item.financeVariant == ChecklistItemFinanceVariant.none
        else { return 0 }

        return item.safeItems.filter { !$0.isCompleted }.count
    }

    private func moveItem(from sources: IndexSet, to destination: Int) {
        guard let from = sources.first else { return }

        modelContext.moveChecklistItem(
            initialIndex: from,
            targetIndex: destination,
            sortedItems: sortedItems
        )
    }
}
