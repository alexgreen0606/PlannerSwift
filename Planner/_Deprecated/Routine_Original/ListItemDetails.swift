//
//  ListItemDetails.swift
//  Planner
//
//  Created by Alex Green on 12/1/25.
//

import Foundation
import SwiftData
import SwiftUI

protocol ListItemDetails: PersistentModel {
    var stableId: UUID { get set }
    var title: String { get set }
    var notes: String { get set }
    var draft: Self? { get set }
    
    // Updates the draft to match this item.
    func syncDraft()
    
    // Updates this item to match its draft.
    func commitDraft()

    init(draftOf item: Self)
}

// MARK: - Extension Helpers

extension ListItemDetails {
    var transitionId: String {
        stableId.uuidString
    }

    var safeDraft: Self {
        if let draft {
            return draft
        }

        let newDraft = Self(draftOf: self)
        draft = newDraft
        return newDraft
    }
}
