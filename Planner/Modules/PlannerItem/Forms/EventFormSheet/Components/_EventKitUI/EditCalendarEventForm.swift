//
//  EditCalendarEventForm.swift
//  Planner
//
//  Created by Alex Green on 12/17/25.
//

import Combine
import EventKit
import EventKitUI
import SwiftUI

struct EditCalendarEventFormView: UIViewControllerRepresentable {
    let event: EKEvent
    let ekEventStore: EKEventStore
    let onSave: (EKEventEditViewAction, EKEvent?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(event: event, ekEventStore: ekEventStore, onSave: onSave)
    }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let vc = EKEventEditViewController()

        vc.eventStore = ekEventStore
        vc.event = event
        vc.editViewDelegate = context.coordinator

        return vc
    }

    func updateUIViewController(
        _: EKEventEditViewController,
        context _: Context
    ) {}

    class Coordinator: NSObject, EKEventEditViewDelegate {
        private let onSave: (EKEventEditViewAction, EKEvent?) -> Void
        private var deletionObserver: AnyCancellable?
        private var hasCompleted = false

        init(
            event: EKEvent,
            ekEventStore: EKEventStore,
            onSave: @escaping (EKEventEditViewAction, EKEvent?) -> Void
        ) {
            self.onSave = onSave
            super.init()

            observeDeletion(of: event, in: ekEventStore)
        }

        func eventEditViewController(
            _ controller: EKEventEditViewController,
            didCompleteWith action: EKEventEditViewAction
        ) {
            complete(with: action, event: controller.event)
        }

        /// Completes the form when its event is deleted.
        ///
        /// Note: Works around an iOS 27 bug. "Delete Event" deletes the event but never calls the
        /// delegate, and the form's own buttons stop working. Remove once iOS calls it again.
        private func observeDeletion(of event: EKEvent, in ekEventStore: EKEventStore) {
            // New events can't be deleted, and never exist in the store.
            guard !event.isNew else { return }

            deletionObserver = NotificationCenter.default
                .publisher(for: .EKEventStoreChanged, object: ekEventStore)
                // Give the delegate time to report the change first (ex: a save that replaces the event).
                .debounce(for: .seconds(0.5), scheduler: DispatchQueue.main)
                .sink { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard !event.refresh() else { return }
                        self?.complete(with: .deleted, event: event)
                    }
                }
        }

        /// Note: Only the first completion counts, since a deletion may be reported twice.
        private func complete(with action: EKEventEditViewAction, event: EKEvent?) {
            guard !hasCompleted else { return }

            hasCompleted = true
            deletionObserver = nil
            onSave(action, event)
        }
    }
}
