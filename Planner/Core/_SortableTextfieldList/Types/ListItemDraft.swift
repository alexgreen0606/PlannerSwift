//
//  ListItemDraft.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import Foundation
import Observation

/// An in-memory editing buffer for a `ListItem`.
///
/// Drafts are stored by `ListEngine` (keyed by the item's ID) so they survive row re-creation
/// while editing. They must be `@Observable` classes so the row's text field can bind to them.
protocol ListItemDraft: AnyObject, Observable {
    associatedtype Item

    var title: String { get set }

    init(item: Item)

    /// Updates this draft to match the item.
    func sync(from item: Item)

    /// Updates the item to match this draft.
    func commit(to item: Item)

    /// Special handler called before creating new items, so that empty-neighbor
    /// checks see the focused item's latest title.
    func commitTitle(to item: Item)
}
