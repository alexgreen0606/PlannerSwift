//
//  CalendarOnboarding.swift
//  Planner
//
//  Created by Alex Green on 7/10/26.
//

import EventKit
import SwiftUI

struct CalendarOnboardingView: View {
    @Binding var screens: [OnboardingScreen]
    let isActive: Bool
    let openNextScreen: () -> Void

    @EnvironmentObject private var calendarService: CalendarService

    // MARK: - Body

    var body: some View {
        OnboardingScreenView(
            isActive: isActive,
            video: .calendar,
            title: "Calendar",
            message:
                "Keep your schedule in one place by syncing your calendar.",
            buttonLabel: "Choose calendar access",
            openNextScreen: requestAccess
        )
    }

    // MARK: - Functions

    private func requestAccess() {
        Task {
            let granted = await calendarService.requestCalendarAccess()

            if !granted {
                screens.removeAll(
                    where: { $0 == OnboardingScreen.contacts }
                )
            }

            openNextScreen()
        }
    }
}
