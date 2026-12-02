//
//  Deduplication.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import SwiftData
import SwiftUI

/// A model that CloudKit sync can duplicate (ex: two devices each create one before they sync).
///
/// Every device keeps the oldest copy. Because the rule only reads synced data, devices that merge
/// at the same moment keep the same copy, rather than each deleting the copy the other kept.
nonisolated protocol Deduplicatable: PersistentModel {
    /// Set when the row is created. Rows that predate this property read `Date.distantPast`.
    var createdAt: Date { get }

    /// Breaks ties between copies with the same `createdAt` (ex: rows that predate it).
    /// Must be synced data, or devices may disagree on the survivor.
    var deduplicationTiebreaker: String { get }
}

extension Deduplicatable {
    nonisolated var deduplicationTiebreaker: String { "" }
}

extension Sequence where Element: Deduplicatable {
    /// The copy every device keeps: the oldest one.
    nonisolated var survivor: Element? {
        self.min(by: isOlder)
    }

    /// Oldest first, in the same order on every device.
    nonisolated var sortedOldestFirst: [Element] {
        sorted(by: isOlder)
    }
}

nonisolated private func isOlder<Model: Deduplicatable>(_ a: Model, than b: Model) -> Bool {
    (a.createdAt, a.deduplicationTiebreaker)
        < (b.createdAt, b.deduplicationTiebreaker)
}

// MARK: - View Trigger

extension View {
    /// Runs `deduplicate` whenever `count` is above one.
    ///
    /// Debounced, and held while CloudKit is importing, so it never merges a half-imported object graph
    /// (ex: a subfolder whose parent hasn't arrived yet looks like a second root folder).
    ///
    /// Note: Only views with duplicates observe the sync monitor, and they do so from a background
    /// view. Sync activity never re-renders the modified view, which keeps list rows cheap.
    func deduplicating(
        count: Int,
        perform deduplicate: @escaping () -> Void
    ) -> some View {
        background {
            if count > 1 {
                DeduplicationTriggerView(
                    count: count,
                    deduplicate: deduplicate
                )
            }
        }
    }
}

// MARK: - Trigger

private struct DeduplicationTriggerView: View {
    let count: Int
    let deduplicate: () -> Void

    @ObservedObject private var syncMonitor = CloudSyncMonitor.shared

    // MARK: - Body

    var body: some View {
        Color.clear
            .task(
                id: Trigger(
                    count: count,
                    isImporting: syncMonitor.isImporting
                )
            ) {
                guard !syncMonitor.isImporting else { return }

                // Imports arrive in bursts. A newer trigger cancels this one.
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }

                deduplicate()
            }
    }

    private struct Trigger: Equatable {
        let count: Int
        let isImporting: Bool
    }
}
