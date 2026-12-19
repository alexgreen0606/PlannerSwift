//
//  ListItemToggleState+PlannerItems.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import SwiftData

extension ListItemToggleState where Item == PlannerItem {
    /// Toggles completion for Planner-owned, EventKit-owned, and routine items.
    ///
    /// Calendar events receive an `EkEventPlannerState` when first placed or toggled. A state
    /// created here has no position, so the event stays where the list shows it (see
    /// `PlannerItem.plannerOrder`).
    static func completion(
        modelContext: @escaping () -> ModelContext?
    ) -> ListItemToggleState<PlannerItem> {
        ListItemToggleState(
            isToggled: { $0.isCompleted },
            setIsToggled: { item, isCompleted in
                switch item.source {
                case .plannerEvent(let event):
                    event.isCompleted = isCompleted

                case .ekEvent(let ekEvent, let state):
                    if let state {
                        state.isCompleted = isCompleted
                        return
                    }

                    guard let modelContext = modelContext() else { return }

                    modelContext.ensureEkEventPlannerState(for: ekEvent)
                        .isCompleted = isCompleted
                
                case .routineEvent(let occurrence):
                    // Completed occurrences keep their content, even if the routine changes later.
                    let state =
                        isCompleted
                        ? occurrence.ensureCustomizedState()
                        : occurrence.ensureState()

                    state.isCompleted = isCompleted

                    // An occurrence only customized to freeze it on completion becomes
                    // generic again, so it follows the routine (and routine exclusion).
                    if !isCompleted,
                        let version = occurrence.version,
                        state.customizedContentMatches(
                            version,
                            originStartOfDay: occurrence.originStartOfDay
                        )
                    {
                        state.revertToRoutine()
                    }
                }
            }
        )
    }
}
