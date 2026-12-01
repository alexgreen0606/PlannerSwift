//
//  ConfirmationConfig+Routine.swift
//  Planner
//
//  Created by Alex Green on 4/17/26.
//

import SwiftUI

/// Confirmations for deleting routines and routine events.
extension ConfirmationConfig {
    // MARK: - Single Delete

    static func deleteRoutineEvent(
        title: String,
        inForm: Bool = false,
        delete: @escaping () -> Void
    ) -> ConfirmationConfig {
        ConfirmationConfig(
            title:
                deleteSingleItemMessage(
                    title: title,
                    type: "recurring event",
                    inForm: inForm
                ),
            message:
                "Upcoming planner and calendar events will be deleted. Past planners are unaffected.",
            actions: [
                ConfirmationAction(
                    title: "Delete Recurring Event",
                    handler: delete
                )
            ]
        )
    }

    // MARK: - Single Weekday Remove

    static func removeRoutineEventFromWeekday(
        item: RoutineEventItem,
        remove: @escaping () -> Void,
        delete: @escaping () -> Void
    ) -> ConfirmationConfig {
        if item.weekdays.count < 2 {
            return ConfirmationConfig.deleteRoutineEvent(
                title: item.title,
                delete: delete
            )
        }

        return ConfirmationConfig(
            title:
                "Remove \"\(item.title)\" from \(item.weekday.label)s?",
            message:
                "Upcoming planner and calendar events will be deleted. Past planners are unaffected. \(UI.GENERIC_DELETE_WARNING)",
            actions: [
                ConfirmationAction(
                    title: "Remove From \(item.weekday.label)s",
                    role: .confirm,
                    handler: remove
                ),
                ConfirmationAction(
                    title: "Delete Everywhere",
                    handler: delete
                ),
            ]
        )
    }

    // MARK: - Bulk Weekday Remove

    static func bulkRemoveRoutineEventsFromWeekday(
        items: [RoutineEventItem],
        weekday: Weekday,
        remove: @escaping () -> Void,
        delete: @escaping () -> Void
    ) -> ConfirmationConfig {
        let count = items.count

        if count == 1, let item = items.first {
            return ConfirmationConfig.removeRoutineEventFromWeekday(
                item: item,
                remove: remove,
                delete: delete
            )
        }

        return ConfirmationConfig(
            title: "Remove \(count) events from \(weekday.label)s?",
            message:
                "Upcoming planner and calendar events will be deleted. Past planners are unaffected. \(UI.GENERIC_DELETE_WARNING)",
            actions: [
                ConfirmationAction(
                    title:
                        "Remove \(count) Recurring Events From \(weekday.label)s",
                    role: .confirm,
                    handler: remove
                ),
                ConfirmationAction(
                    title: "Delete \(count) Recurring Events Everywhere",
                    handler: delete
                ),
            ]
        )
    }

    // MARK: - Routine Delete

    static func deleteRoutine(
        weekday: Weekday,
        delete: @escaping () -> Void
    ) -> ConfirmationConfig {
        ConfirmationConfig(
            title:
                "Delete \(weekday.label) routine?",
            message:
                "Upcoming planner and calendar events will be deleted. Past planners are unaffected. \(UI.GENERIC_DELETE_WARNING)",
            actions: [
                ConfirmationAction(
                    title: "Delete \(weekday.label) Routine",
                    handler: delete
                )
            ]
        )
    }
}
