//
//  WelcomeOnboarding.swift
//  Planner
//
//  Created by Alex Green on 7/12/26.
//

import SwiftUI

struct WelcomeOnboardingView: View {
    let isActive: Bool
    let openNextScreen: () -> Void

    @State private var visibleFeatures: Int = 0

    // MARK: - Body

    var body: some View {
        OnboardingScreenView(
            isActive: isActive,
            title: "Welcome to your Planner",
            message: "Just a few quick steps to get everything set up.",
            buttonLabel: "Begin",
            openNextScreen: openNextScreen
        ) {
            VStack(alignment: .leading, spacing: 20) {
                feature(
                    title: "Create Checklists",
                    iconName: "list.bullet",
                    index: 0
                )

                feature(
                    title: "Schedule Events",
                    iconName: "calendar.day.timeline.leading",
                    index: 1
                )

                feature(
                    title: "Build Routines",
                    iconName: "repeat",
                    index: 2
                )

                feature(
                    title: "Plan Trips",
                    iconName: "airplane",
                    index: 3
                )
            }
        }

        // MARK: Incrementally display the features.

        .task(id: isActive) {
            guard isActive, visibleFeatures == 0 else { return }

            for i in 0..<4 {
                try? await Task.sleep(for: .seconds(i == 0 ? 0.1 : 0.3))

                withAnimation(.linear(duration: 0.6)) {
                    visibleFeatures = i + 1
                }
            }
        }
    }

    // MARK: - View Builders

    @ViewBuilder
    private func feature(
        title: String,
        iconName: String,
        index: Int
    ) -> some View {
        AdornedValue(
            title,
            iconConfig: IconConfig(
                name: iconName
            ),
            color: Color.label,
            scale: 1.4
        )
        .scaleEffect(visibleFeatures > index ? 1 : 0.6)
        .opacity(visibleFeatures > index ? 1 : 0)
        .offset(y: visibleFeatures > index ? 0 : 16)
    }
}
