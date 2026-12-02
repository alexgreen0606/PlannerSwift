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

    private init() {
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

    private func update(importId: UUID, isFinished: Bool) {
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
