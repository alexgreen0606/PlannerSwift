//
//  OnboardingComplete.swift
//  Planner
//
//  Created by Alex Green on 7/14/26.
//

import SwiftUI

struct OnboardingCompleteView: View {
    let isActive: Bool
    let openNextScreen: () -> Void

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    // MARK: - Body

    var body: some View {
        OnboardingScreenView(
            isActive: isActive,
            title: "You're all set!",
            message:
                "Customize your experience even more in Settings. Happy planning!",
            buttonLabel: "Enter planner",
            openNextScreen: openNextScreen
        ) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 96))
                .foregroundStyle(accentColor.swiftUiColor)
                .symbolEffect(.bounce, value: isActive)
        }
    }
}
