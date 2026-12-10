//
//  ContactsOnboarding.swift
//  Planner
//
//  Created by Alex Green on 7/10/26.
//

import Contacts
import SwiftUI

struct ContactsOnboardingView: View {
    let isActive: Bool
    let openNextScreen: () -> Void

    @EnvironmentObject private var calendarService: CalendarService

    // MARK: - Body

    var body: some View {
        OnboardingScreenView(
            isActive: isActive,
            video: .contacts,
            title: "Contacts",
            message:
                "Never miss another birthday by syncing your contacts!",
            buttonLabel: "Choose contacts access",
            openNextScreen: requestAccess
        )
    }

    // MARK: - Functions

    private func requestAccess() {
        Task {
            await calendarService.requestContactsAccess()
            openNextScreen()
        }
    }
}
