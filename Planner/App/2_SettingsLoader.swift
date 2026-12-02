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

    /// The same copy deduplication keeps, so merging rarely swaps the settings in use.
    private var settings: Settings? {
        plannerSettingsList.survivor
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            if let settings {
                EnvironmentLoaderView(
                    modelContext: modelContext,
                    settings: settings
                )
                // The services hold onto this copy. When an older copy syncs in and replaces it,
                // rebuild them before the old copy is deleted out from under them.
                .id(ObjectIdentifier(settings))
            }
        }
        .onChange(of: settings == nil, initial: true) { _, isMissing in
            if isMissing {
                modelContext.ensureSettings()
            }
        }
        .deduplicating(count: plannerSettingsList.count) {
            modelContext.deduplicateSettings()
        }
    }
}
