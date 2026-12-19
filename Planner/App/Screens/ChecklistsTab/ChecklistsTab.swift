//
//  ChecklistsTab.swift
//  Planner
//
//  Created by Alex Green on 12/14/25.
//

import SwiftData
import SwiftUI

struct ChecklistsTabView: View {
    let settings: Settings

    @Environment(\.modelContext) private var modelContext

    /// Only one item should exist without a parent. Duplicates and orphans are merged into it.
    @Query(
        filter: ChecklistItem.parentlessItems
    ) var rootFolders: [ChecklistItem]

    /// Holds every checklist item in memory for the life of the tab.
    ///
    /// The model context only weakly retains unchanged models. Without this, the items a folder's
    /// sums traverse (via `items` relationships) are freed after each render, and the checklist
    /// screen later edits freshly fetched instances. Those edits never reach the folder views'
    /// observation, so their sums go stale when an item is completed or un-completed.
    @Query private var allChecklistItems: [ChecklistItem]

    @State private var folderPath = NavigationPath()
    @State private var checklistCoverContext: ChecklistCoverContext?

    @Namespace private var namespace

    /// The same folder deduplication keeps, so merging never swaps the folder on screen.
    private var rootFolder: ChecklistItem? {
        rootFolders.filter { $0.type == .folder }.survivor
    }

    // MARK: Body

    var body: some View {
        // Reading the query is what performs the fetch that retains the items.
        let _ = allChecklistItems.count

        ZStack {
            content
        }
        .onChange(of: rootFolder == nil, initial: true) { _, isMissing in
            if isMissing {
                modelContext.ensureRootFolder()
            }
        }
        .deduplicating(count: rootFolders.count) {
            modelContext.deduplicateRootFolders()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let rootFolder {
            ToastRootView {
                NavigationStack(path: $folderPath) {
                    // MARK: Root Folder
                    ChecklistItemLoaderView(
                        stableId: rootFolder.stableId
                    ) { context in
                        FolderRootView(
                            folder: context.item,
                            sortedItems: context.sortedItems,
                            rootFolder: rootFolder,
                            namespace: namespace,
                            settings: settings,
                            openItem: openItem
                        )
                    }
                    .navigationDestination(for: ChecklistItem.self) { item in
                        if item.type == .folder {
                            ChecklistItemLoaderView(
                                stableId: item.stableId
                            ) { context in
                                // MARK: Child Folder
                                FolderRootView(
                                    folder: context.item,
                                    sortedItems: context.sortedItems,
                                    rootFolder: rootFolder,
                                    namespace: namespace,
                                    settings: settings,
                                    openItem: openItem
                                )
                            }
                        }
                    }
                }

                // MARK: Checklist Root

                .fullScreenCover(item: $checklistCoverContext) { context in
                    ChecklistItemLoaderView(
                        stableId: context.id
                    ) { context in
                        ChecklistRootView(
                            checklist: context.item,
                            sortedItems: context.sortedItems,
                            rootFolder: rootFolder,
                            settings: settings,
                            openItem: openItem
                        )
                    }
                    .id(context.id)
                    .navigationTransition(
                        .zoom(
                            sourceID: context.id,
                            in: namespace
                        )
                    )
                    .interactiveDismissDisabled(true)
                }
            }
        }
    }

    // MARK: Functions

    private func openItem(_ item: ChecklistItem, from source: ChecklistItem) {
        let isInCurrentFolder = source.safeItems.contains(where: {
            $0.stableId == item.stableId
        })

        if !isInCurrentFolder {
            jumpToParent(of: item)
        }

        if item.type == .folder {
            folderPath.append(item)
        } else {
            checklistCoverContext = ChecklistCoverContext(id: item.stableId)
        }
    }

    private func jumpToParent(of item: ChecklistItem) {
        folderPath = item.pathToParent
    }
}

// MARK: - Cover Context

private struct ChecklistCoverContext: Identifiable {
    let id: UUID
}
