//
//  CalendarWeekRow.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import SwiftUI

/// A single week of the calendar's day cells (number, today highlight, tap).
///
/// Items are drawn separately by `CalendarWeekItemsView`, layered over the cells once the month's
/// content loads, so the cells never rebuild when it does.
struct CalendarWeekRowView: View {
    /// The 7 datestamps of this week. Nil entries are padding cells.
    let datestamps: [String?]
    let namespace: Namespace.ID

    // MARK: Layout Constants

    /// Padding above and below each day cell's content.
    static let VERTICAL_PADDING: CGFloat = 4
    static let DAY_NUMBER_HEIGHT: CGFloat = 22
    /// Vertical padding around the item area: the gap between the day number and the first lane,
    /// and the gap between the remaining count and the bottom of the cell.
    static let ITEM_AREA_VERTICAL_PADDING: CGFloat = 4
    /// Fixed scale for all calendar text. Font sizes are set explicitly, so they ignore Dynamic Type.
    static let TEXT_SCALE = 0.8
    static let TEXT_SIZE = Layout.TEXT * TEXT_SCALE
    static let TEXT_WEIGHT: Font.Weight = .medium
    static let TEXT_DESIGN: Font.Design = .rounded
    /// Padding above and below a segment's title.
    static let SEGMENT_VERTICAL_PADDING: CGFloat = 1
    /// Gap between stacked lanes.
    static let LANE_SPACING: CGFloat = 2
    /// Fits one line of calendar text plus the segment's vertical padding and the lane spacing.
    static let LANE_HEIGHT: CGFloat = ceil(
        UIFont.systemFont(ofSize: TEXT_SIZE).lineHeight
            + SEGMENT_VERTICAL_PADDING * 2
            + LANE_SPACING
    )

    /// Number of lanes each week shows. Items beyond these are counted as remaining.
    static let LANE_COUNT = 4
    /// Height of the item area: the visible lanes plus one more for the remaining count.
    static let ITEM_AREA_HEIGHT = LANE_HEIGHT * CGFloat(LANE_COUNT + 1)
    /// The full height of a row, including the cells' vertical padding.
    static let ROW_HEIGHT =
        VERTICAL_PADDING * 2 + DAY_NUMBER_HEIGHT + ITEM_AREA_VERTICAL_PADDING
        * 2
        + ITEM_AREA_HEIGHT

    /// The height inside each cell's vertical padding.
    private var contentHeight: CGFloat {
        Self.ROW_HEIGHT - Self.VERTICAL_PADDING * 2
    }

    // MARK: - Body

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { column in
                if let datestamp = datestamps[column] {
                    CalendarDayCellView(
                        datestamp: datestamp,
                        height: contentHeight,
                        namespace: namespace
                    )
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.ROW_HEIGHT)
                }
            }
        }
    }
}

// MARK: - Day Cell

private struct CalendarDayCellView: View {
    let datestamp: String
    let height: CGFloat
    let namespace: Namespace.ID

    private let BORDER_RADIUS: CGFloat = 8

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @EnvironmentObject private var todayService: TodayService
    @EnvironmentObject private var plannerCoverStore: PlannerCoverStore

    private var isToday: Bool {
        datestamp == todayService.todaystamp
    }

    private var digitColor: Color {
        if isToday { return Color.inverseLabel }
        return datestamp.isWeekend ? Color.secondary : Color.label
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {
            Text(String(datestamp.dayDigit ?? 0))
                .fontWeight(.black)
                .fontDesign(.rounded)
                .foregroundStyle(digitColor)
                // Note: Only the digit zooms into the planner, not the whole cell.
                .matchedTransitionSource(
                    id: datestamp,
                    in: namespace
                )
                .frame(maxWidth: .infinity)
                .frame(height: CalendarWeekRowView.DAY_NUMBER_HEIGHT)
                .background {
                    if isToday {
                        UnevenRoundedRectangle(
                            topLeadingRadius: BORDER_RADIUS,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: BORDER_RADIUS
                        )
                        .fill(accentColor.swiftUiColor)
                    }
                }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
        .overlay {
            if isToday {
                RoundedRectangle(cornerRadius: BORDER_RADIUS)
                    .strokeBorder(accentColor.swiftUiColor, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .padding(.vertical, CalendarWeekRowView.VERTICAL_PADDING)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.tertiary)
                .frame(height: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            plannerCoverStore.context = PlannerCoverContext(
                datestamp: datestamp
            )
        }
    }
}
