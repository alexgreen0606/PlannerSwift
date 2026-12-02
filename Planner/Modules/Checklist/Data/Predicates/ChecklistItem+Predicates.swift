//
//  ChecklistItem+Predicates.swift
//  Planner
//
//  Created by Alex Green on 6/28/26.
//

import SwiftUI

extension ChecklistItem {
    static func checklistItems(
        parentId: UUID
    ) -> Predicate<ChecklistItem> {
        #Predicate<ChecklistItem> {
            $0.parent?.stableId == parentId
        }
    }

    static func checklistItems(
        stableId: UUID
    ) -> Predicate<ChecklistItem> {
        #Predicate<ChecklistItem> {
            $0.stableId == stableId
        }
    }

    /// Every parentless item: the root folder, plus any duplicates or orphans awaiting deduplication.
    /// Use `survivor` on the folders to pick the root.
    static var parentlessItems: Predicate<ChecklistItem> = #Predicate<ChecklistItem>
    {
        $0.parent == nil
    }
}
