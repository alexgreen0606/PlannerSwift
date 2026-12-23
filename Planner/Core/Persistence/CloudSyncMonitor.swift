//
//  CloudSyncMonitor.swift
//  Planner
//
//  Created by Alex Green on 12/1/26.
//

import Combine
import CoreData

/// Tracks whether CloudKit is importing records into the store.
///
/// SwiftData syncs through `NSPersistentCloudKitContainer`, which posts an event when each import starts and ends.
/// Note: If no events arrive, `isImporting` stays false and callers behave as if sync were idle.
final class CloudSyncMonitor: ObservableObject {
    static let shared = CloudSyncMonitor()

    @Published private(set) var isImporting = false

    private var activeImportIds: Set<UUID> = []
    private var observer: NSObjectProtocol?

    /// Note: Use `shared`. Only tests create their own.
    init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard
                let event = notification.userInfo?[
                    NSPersistentCloudKitContainer.eventNotificationUserInfoKey
                ] as? NSPersistentCloudKitContainer.Event,
                event.type == .import
            else {
                return
            }

            let id = event.identifier
            let isFinished = event.endDate != nil

            MainActor.assumeIsolated {
                self?.update(importId: id, isFinished: isFinished)
            }
        }
    }

    /// Fires on the main thread once importing has stopped for a second.
    /// Note: Imports arrive in bursts, so a short gap between them doesn't count as finished.
    var importsSettled: AnyPublisher<Void, Never> {
        $isImporting
            .removeDuplicates()
            // The current state isn't a change.
            .dropFirst()
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .filter { !$0 }
            .map { _ in () }
            .eraseToAnyPublisher()
    }

    /// Note: Only called by the observer and tests.
    func update(importId: UUID, isFinished: Bool) {
        if isFinished {
            activeImportIds.remove(importId)
        } else {
            activeImportIds.insert(importId)
        }

        let isImporting = !activeImportIds.isEmpty
        if self.isImporting != isImporting {
            self.isImporting = isImporting
        }
    }
}
