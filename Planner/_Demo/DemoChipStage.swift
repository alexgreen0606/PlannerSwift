//
//  DemoChipStage.swift
//  Planner
//
//  Created by Alex Green on 12/7/26.
//

#if DEBUG

import SwiftUI

/// Shows a single planner chip on an empty screen, a third of the way down, for the contacts and
/// location demo videos. The chip is the real one, so tapping it opens its real sheet.
struct DemoChipStageView: View {
    @Binding var showLocationSheet: Bool
    let planner: Planner
    let sortedBirthdayItems: [PlannerBirthdayItem]
    let settings: Settings
    let namespace: Namespace.ID

    /// Where the chip's center sits, as a fraction of the screen's height.
    /// Note: Kept high, since the onboarding title and button cover the bottom of the video.
    private let VERTICAL_POSITION: CGFloat = 1 / 3

    // MARK: - Body

    var body: some View {
        GeometryReader { proxy in
            chip
                .position(
                    x: proxy.size.width / 2,
                    y: proxy.size.height * VERTICAL_POSITION
                )
        }
        .ignoresSafeArea()
        .background(Color.appBackground.ignoresSafeArea())
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    // MARK: - View Builders

    @ViewBuilder
    private var chip: some View {
        if DemoData.scene == .contacts, let birthday = sortedBirthdayItems.first {
            BirthdayChipView(
                item: birthday,
                settings: settings,
                namespace: namespace
            )
        } else if DemoData.scene == .location {
            LocationChipView(
                showLocationSheet: $showLocationSheet,
                locationLabel: planner.locationLabel(settings: settings),
                planner: planner,
                settings: settings,
                namespace: namespace
            )
        }
    }
}

#endif
