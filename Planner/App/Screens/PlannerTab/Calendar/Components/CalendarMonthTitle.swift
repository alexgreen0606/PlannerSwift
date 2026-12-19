//
//  CalendarMonthTitle.swift
//  Planner
//
//  Created by Alex Green on 11/18/26.
//

import SwiftUI

/// The month's short name, centered above its first day.
///
/// Separate from the grid so scrolling to a month lands on its first week, not this label.
struct CalendarMonthTitleView: View {
    let datestamps: [String?]
    
    // MARK: - Body

    @ViewBuilder
    var body: some View {
        if let firstColumn = datestamps.firstIndex(where: { $0 != nil }),
            let firstDatestamp = datestamps[firstColumn]
        {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { column in
                    Text(firstDatestamp.conciseMonth)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundColor(.label)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)
                        // Note: Every column holds the text so the row keeps its height.
                        .opacity(column == firstColumn ? 1 : 0)
                }
            }
        }
    }
}
