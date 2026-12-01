//
//  CalendarMonthHeader.swift
//  Planner
//
//  Created by Alex Green on 11/28/26.
//

import SwiftUI

/// A month's pinned section header: month, year and the weekday columns.
struct CalendarMonthHeaderView: View {
    let monthstamp: String
    let weekdayColumns: [GridItem]

    // MARK: - Body

    var body: some View {
        VStack(spacing: 8) {
            monthHeader

            WeekdayHeaderColumnsView(
                columns: weekdayColumns
            )
        }
    }

    // MARK: - View Builders

    /// Month and year. Smaller than the other pages' `PageTitle` to leave room for the grid.
    private var monthHeader: some View {
        HStack {
            Text(monthstamp.month)
                .font(
                    .system(
                        size: 22,
                        weight: .bold,
                        design: .rounded
                    )
                )
            
            Spacer()
            
            YearSectionHeader(monthstamp.year)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }
}
