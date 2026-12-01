//
//  2_SettingsLoader.swift
//  Planner
//
//  Created by Alex Green on 6/28/26.
//

import SwiftData
import SwiftUI

struct SettingsLoaderView: View {

    @Environment(\.modelContext) private var modelContext

    @Query private var plannerSettingsList: [Settings]

    private var settings: Settings? {
        plannerSettingsList.first
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            if let settings {
                EnvironmentLoaderView(
                    modelContext: modelContext,
                    settings: settings
                )
            }
        }
        .task {
            modelContext.ensureSettings(
                settings: plannerSettingsList
            )
        }
    }
}
