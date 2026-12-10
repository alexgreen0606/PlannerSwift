//
//  HomeOnboarding.swift
//  Planner
//
//  Created by Alex Green on 7/11/26.
//

import SwiftData
import SwiftUI

struct HomeOnboardingView: View {
    let isActive: Bool
    let settings: Settings
    let openNextScreen: () -> Void

    @AppStorage("accentColor") var accentColor: AccentColor =
        .blue

    @Environment(\.modelContext) private var modelContext

    @State private var showLocationSheet: Bool = false

    @State private var homeLocation: Location? = nil

    // MARK: - Body

    var body: some View {
        OnboardingScreenView(
            isActive: isActive,
            title: "Home Location",
            message:
                "Your home location keeps event times accurate when planning across different time zones.",
            buttonLabel: "Choose home location",
            openNextScreen: {
                showLocationSheet = true
            }
        ) {
            Image(systemName: "house.fill")
                .font(.system(size: 96))
                .foregroundStyle(accentColor.swiftUiColor)
        }

        // MARK: Location Search Form

        .sheet(
            isPresented: $showLocationSheet,
            onDismiss: saveSelection
        ) {
            LocationFormView(
                variant: .home,
                initialLocation: homeLocation,
                settings: settings,
                saveSelection: { location in
                    homeLocation = location
                }
            )
        }
    }

    // MARK: - Functions

    /// Saves the chosen home and moves on once the sheet is gone. Stays put if none was chosen.
    private func saveSelection() {
        guard let homeLocation else {
            return
        }

        modelContext.updateHomeLocation(
            in: settings,
            to: homeLocation
        )

        withAnimation {
            openNextScreen()
        }
    }
}
