//
//  CalendarWeekItems.swift
//  Planner
//
//  Created by Alex Green on 11/26/26.
//

import SwiftUI

/// A week's items, drawn in fixed-height lanes so they can stretch across every day they cover.
/// Sized to sit exactly over its `CalendarWeekRowView`.
struct CalendarWeekItemsView: View {
    let layout: CalendarWeekLayout
    let settings: Settings

    private typealias Row = CalendarWeekRowView

    /// Top of the item area, measured from the top of the row.
    private var itemAreaTop: CGFloat {
        Row.VERTICAL_PADDING + Row.DAY_NUMBER_HEIGHT
            + Row.ITEM_AREA_VERTICAL_PADDING
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geo in
            itemLayer(layout, columnWidth: geo.size.width / 7)
        }
        .frame(height: Row.ITEM_AREA_HEIGHT, alignment: .top)
        .clipped()
        .padding(.top, itemAreaTop)
        .frame(height: Row.ROW_HEIGHT, alignment: .top)
        .allowsHitTesting(false)
    }

    // MARK: - View Builders

    private func itemLayer(
        _ layout: CalendarWeekLayout,
        columnWidth: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            segmentLayer(layout, columnWidth: columnWidth)
            remainingCountLayer(layout, columnWidth: columnWidth)
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .topLeading
        )
    }

    private func segmentLayer(
        _ layout: CalendarWeekLayout,
        columnWidth: CGFloat
    ) -> some View {
        ForEach(layout.segments) { segment in
            CalendarSegmentView(
                segment: segment,
                settings: settings
            )
            .frame(
                width: columnWidth * CGFloat(segment.span),
                height: Row.LANE_HEIGHT,
                alignment: .leading
            )
            .clipped()
            .offset(
                x: columnWidth * CGFloat(segment.startColumn),
                y: Row.LANE_HEIGHT * CGFloat(segment.lane)
            )
        }
    }

    private func remainingCountLayer(
        _ layout: CalendarWeekLayout,
        columnWidth: CGFloat
    ) -> some View {
        ForEach(0..<7, id: \.self) { column in
            let count = layout.remainingCounts[column]

            if count > 0 {
                // Note: Sits in the lane reserved just below the visible lanes.
                Text("+\(count)")
                    .font(
                        .system(
                            size: Row.TEXT_SIZE,
                            weight: .bold,
                            design: .rounded
                        )
                    )
                    .foregroundStyle(Color.secondary)
                    .frame(width: columnWidth, height: Row.LANE_HEIGHT)
                    .offset(
                        x: columnWidth * CGFloat(column),
                        y: Row.LANE_HEIGHT * CGFloat(Row.LANE_COUNT)
                    )
            }
        }
    }
}

// MARK: - Segment

/// One item's run within a week. The title starts at the leading edge and may stretch across
/// every day the item covers.
///
/// Calendar events and trips sit in a tinted glass chip spanning the full run, matching the
/// planner's chips. Where the item wraps across weeks, the chip runs flush to the row's edge with
/// square corners, and is only rounded where the item actually begins and ends.
/// Planner events are drawn as plain text.
private struct CalendarSegmentView: View {
    let segment: CalendarSegment
    let settings: Settings

    private let HORIZONTAL_INSET: CGFloat = 2
    private let CHIP_CORNER_RADIUS: CGFloat = 4
    private let CHIP_HORIZONTAL_PADDING: CGFloat = 3
    private let CHIP_TINT_OPACITY = 0.1
    /// Fraction of a single day's width used to fade out the title.
    private let FADE_FRACTION_OF_DAY = 0.15

    /// Where the fade begins, so it always covers the last 15% of the final day.
    private var fadeStart: Double {
        1 - FADE_FRACTION_OF_DAY / Double(max(1, segment.span))
    }

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    private var item: CalendarItem {
        segment.item
    }

    /// Matches the calendar text size so it fits within a lane.
    private let CONTACT_PHOTO_SIZE = CalendarWeekRowView.TEXT_SIZE
    private let ICON_SCALE: Image.Scale = .small

    private var contactPhoto: UIImage? {
        guard case .birthday(let birthday) = item.kind,
            let data = birthday.thumbnailData
        else { return nil }

        return UIImage(data: data)
    }

    /// Calendar events (including birthdays) and trips are drawn as glass chips.
    private var isChip: Bool {
        switch item.kind {
        case .ekEvent, .birthday, .trip:
            true
        case .plannerEvent, .routineEvent:
            false
        }
    }

    /// Matches the planner's chips: birthdays with a contact photo use plain glass.
    private var chipTint: Color? {
        switch item.kind {
        case .trip:
            accentColor.swiftUiColor
        case .ekEvent(let ekEvent):
            ekEvent.calendarColor(accentColor: accentColor)
        case .birthday(let birthday):
            contactPhoto == nil
                ? birthday.ekEvent.calendarColor(accentColor: accentColor)
                : nil
        case .plannerEvent, .routineEvent:
            nil
        }
    }

    /// Square on any side where the item wraps to or from another week.
    private var chipShape: UnevenRoundedRectangle {
        let leadingRadius = segment.isContinuation ? 0 : CHIP_CORNER_RADIUS
        let trailingRadius = segment.continuesAfter ? 0 : CHIP_CORNER_RADIUS

        return UnevenRoundedRectangle(
            topLeadingRadius: leadingRadius,
            bottomLeadingRadius: leadingRadius,
            bottomTrailingRadius: trailingRadius,
            topTrailingRadius: trailingRadius
        )
    }

    /// Chips run flush to the row's edge where the item wraps to or from another week.
    private var leadingInset: CGFloat {
        isChip && segment.isContinuation ? 0 : HORIZONTAL_INSET
    }

    private var trailingInset: CGFloat {
        isChip && segment.continuesAfter ? 0 : HORIZONTAL_INSET
    }

    private var iconConfig: IconConfig? {
        guard !segment.isContinuation else { return nil }

        switch item.kind {
        case .trip:
            return IconConfig(name: "suitcase", scale: ICON_SCALE)
        case .birthday(let birthday):
            let ekEvent = birthday.ekEvent
            let calendarColor = ekEvent.calendarColor(accentColor: accentColor)

            return IconConfig(
                name: ekEvent.calendarSystemImageName(settings: settings),
                primaryColor: calendarColor,
                secondaryColor: calendarColor,
                scale: ICON_SCALE
            )
        case .ekEvent(let ekEvent):
            let calendarColor = ekEvent.calendarColor(accentColor: accentColor)

            return IconConfig(
                name: ekEvent.calendarSystemImageName(settings: settings),
                primaryColor: calendarColor,
                secondaryColor: calendarColor,
                scale: ICON_SCALE
            )
        case .plannerEvent, .routineEvent:
            return nil
        }
    }

    // MARK: - Body

    var body: some View {
        // Note: The label is an overlay so its natural width never affects layout.
        // It always starts at the first day and is clipped to the segment's days.
        Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .leading) {
                label
            }
            .clipped()
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: fadeStart),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
            .padding(.horizontal, isChip ? CHIP_HORIZONTAL_PADDING : 0)
            .padding(.vertical, CalendarWeekRowView.SEGMENT_VERTICAL_PADDING)
            .background {
                if isChip {
                    chipBackground
                }
            }
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
            .padding(.bottom, CalendarWeekRowView.LANE_SPACING)
    }

    // MARK: - View Builders

    /// A flat stand-in for the planner's tinted glass chips. Glass re-renders its backdrop every
    /// frame while scrolling, and here the backdrop is only the plain app background anyway.
    /// Opaque, so the today border doesn't show through.
    private var chipBackground: some View {
        ZStack {
            chipShape.fill(Color.appBackground)
            chipShape.fill(.fill.tertiary)

            if let chipTint {
                chipShape.fill(chipTint.opacity(CHIP_TINT_OPACITY))
            }

            // Note: Mimics the glass's light rim.
            chipShape.strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
        }
    }

    private var label: some View {
        HStack(
            spacing: Layout.DEFAULT_ADORNMENT_SPACING
                * CalendarWeekRowView.TEXT_SCALE
        ) {
            if item.isCompleted {
                Image(systemName: "checkmark")
                    .imageScale(ICON_SCALE)
                    .font(
                        .system(
                            size: CalendarWeekRowView.TEXT_SIZE,
                            weight: CalendarWeekRowView.TEXT_WEIGHT,
                            design: CalendarWeekRowView.TEXT_DESIGN
                        )
                    )
            }

            if let contactPhoto, !segment.isContinuation {
                Image(uiImage: contactPhoto)
                    .resizable()
                    .scaledToFill()
                    .frame(
                        width: CONTACT_PHOTO_SIZE,
                        height: CONTACT_PHOTO_SIZE
                    )
                    .clipShape(Circle())

                Value(
                    item.title,
                    color: .label,
                    scale: CalendarWeekRowView.TEXT_SCALE,
                    weight: CalendarWeekRowView.TEXT_WEIGHT,
                    design: CalendarWeekRowView.TEXT_DESIGN
                )
                .lineLimit(1)
            } else {
                AdornedValue(
                    item.title,
                    iconConfig: iconConfig,
                    lineLimit: 1,
                    color: .label,
                    scale: CalendarWeekRowView.TEXT_SCALE,
                    weight: CalendarWeekRowView.TEXT_WEIGHT,
                    design: CalendarWeekRowView.TEXT_DESIGN
                )
            }
        }
        .fixedSize()
    }
}
