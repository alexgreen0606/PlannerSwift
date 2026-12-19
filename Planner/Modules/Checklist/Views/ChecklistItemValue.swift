//
//  ChecklistItemValue.swift
//  Planner
//
//  Created by Alex Green on 9/25/26.
//

import SwiftData
import SwiftUI

struct ChecklistItemValueView: View {
    let item: ChecklistItem
    var completed: Bool = false

    // MARK: - Body

    var body: some View {
        // Computed inside `body` so the view observes every descendant it reads, and updates when
        // one is completed or edited elsewhere (ex: from inside a checklist).
        let value = item.sum(completed: completed)

        Text(value, format: .currency(code: "USD"))
            .font(
                .system(size: 12, weight: .black, design: .rounded)
            )
            .foregroundStyle(
                value == 0 ? Color.label : value < 0 ? Color.red : Color.green
            )
    }
}
