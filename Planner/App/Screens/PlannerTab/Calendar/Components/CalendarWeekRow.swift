//
//  CalendarWeekRow.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import SwiftUI

/// A single week of the calendar's day cells (number, today's circle, tap).
///
/// Items are drawn separately by `CalendarWeekItemsView`, layered over the cells once the month's
/// content loads, so the cells never rebuild when it does.
struct CalendarWeekRowView: View {
    /// The 7 datestamps of this week. Nil entries are padding cells.
    let datestamps: [String?]
    let namespace: Namespace.ID

    // MARK: Layout Constants

    /// The full height of a row, including the cells' vertical padding.
    static let ROW_HEIGHT: CGFloat = 134
    /// Padding above and below each day cell's content. Today's circle sits this far below the line
    /// above, and the last lane ends this far above the next week's line.
    static let VERTICAL_PADDING: CGFloat = 4
    /// Fits today's circle, so it keeps the cell's padding from the line above and the first item.
    static let DAY_NUMBER_HEIGHT: CGFloat = 28
    /// The gap between the day number and the first lane.
    static let ITEM_AREA_TOP_PADDING: CGFloat = 4
    /// Number of lanes each week shows. Items beyond these are counted as remaining.
    static let LANE_COUNT = 4
    /// Gap between stacked lanes.
    static let LANE_SPACING: CGFloat = 2
    /// Padding above and below a segment's title.
    static let SEGMENT_VERTICAL_PADDING: CGFloat = 1

    /// Height of the item area: the rest of the row below the day number.
    static let ITEM_AREA_HEIGHT =
        ROW_HEIGHT - VERTICAL_PADDING * 2 - DAY_NUMBER_HEIGHT
        - ITEM_AREA_TOP_PADDING
    /// One lane and the gap below it. The visible lanes plus one more for the remaining count fill
    /// the item area, with no gap after the last.
    static let LANE_HEIGHT =
        (ITEM_AREA_HEIGHT + LANE_SPACING) / CGFloat(LANE_COUNT + 1)

    /// The largest text that fits a lane. Font sizes are set explicitly, so they ignore Dynamic Type.
    static let TEXT_SIZE =
        (LANE_HEIGHT - LANE_SPACING - SEGMENT_VERTICAL_PADDING * 2)
        / UIFont.systemFont(ofSize: 1).lineHeight
    /// Scale for all calendar text, relative to the app's standard text size.
    static let TEXT_SCALE = TEXT_SIZE / Layout.TEXT
    static let TEXT_WEIGHT: Font.Weight = .medium
    static let TEXT_DESIGN: Font.Design = .rounded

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

    /// Today's circle. Fills the day number's row.
    private let INDICATOR_SIZE = CalendarWeekRowView.DAY_NUMBER_HEIGHT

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
                .frame(width: INDICATOR_SIZE, height: INDICATOR_SIZE)
                // Note: Only the digit zooms into the planner, not the whole cell.
                .matchedTransitionSource(
                    id: datestamp,
                    in: namespace
                )
                .background {
                    if isToday {
                        Circle()
                            .fill(accentColor.swiftUiColor)
                    }
                }
                .onAppear {
                    if isToday {
                        plannerCoverStore.markTodaySourceReady()
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: CalendarWeekRowView.DAY_NUMBER_HEIGHT)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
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
