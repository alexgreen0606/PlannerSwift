//
//  ListItem.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import Foundation
import Observation

/// Any row that can be rendered by `SortableTextfieldListView`.
///
/// Conforming types do not need to be SwiftData models. They can be
/// lightweight value types that wrap other data (ex: `PlannerItem` wraps a `PlannerEvent`
/// or an `EKEvent`). Editing happens through a separate `Draft` object owned by `ListEngine`.
protocol ListItem: Identifiable {
    associatedtype Draft: ListItemDraft where Draft.Item == Self

    /// The live title displayed while the row is not being edited.
    var title: String { get }

    var notes: String { get }

    /// When false, tapping the title calls `onAdornmentClick` instead of editing inline.
    var allowsEditing: Bool { get }
}

// MARK: - Extension Helpers

extension ListItem {
    var allowsEditing: Bool {
        true
    }
}
