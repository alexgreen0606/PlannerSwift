//
//  ModelContext+Settings.swift
//  Planner
//
//  Created by Alex Green on 2/12/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

extension ModelContext {
    // MARK: - ENSURE / DEDUPLICATION

    /// Creates the settings when none exist.
    /// Note: Duplicates are merged separately, by `deduplicateSettings`.
    @MainActor
    func ensureSettings() {
        guard let settingsList = fetchAllSettings(), settingsList.isEmpty
        else {
            return
        }

        insert(Settings())
        safeSave("ModelContext+Settings ensureSettings")
    }

    /// Merges every copy into the oldest one.
    @MainActor
    func deduplicateSettings() {
        guard let settingsList = fetchAllSettings()?.sortedOldestFirst,
            settingsList.count > 1,
            let merged = settingsList.first
        else {
            return
        }

        // Older copies merge first, so their values win any conflicts.
        for settings in settingsList.dropFirst() {
            // Merge calendar icons.
            merged.calendarIconMap.merge(settings.calendarIconMap) { old, _ in
                old
            }

            // Merge hidden calendars.
            merged.hiddenCalendarIds.formUnion(settings.hiddenCalendarIds)

            // Merge home location.
            if let location = settings.homeLocation, merged.homeLocation == nil
            {
                merged.homeLocation = location
                location.settings = merged
                settings.homeLocation = nil
            }

            delete(settings)
        }

        safeSave("ModelContext+Settings deduplicateSettings")
    }

    @MainActor
    private func fetchAllSettings() -> [Settings]? {
        do {
            return try fetch(FetchDescriptor<Settings>())
        } catch {
            assertionFailure(
                "ERROR ModelContext+Settings fetchAllSettings: \(error)"
            )
            return nil
        }
    }

    // MARK: - UPDATE

    @MainActor
    func updateHomeLocation(
        in settings: Settings,
        to location: Location?
    ) {
        settings.homeLocation = location
        safeSave("ModelContext+Settings updateHomeLocation")
    }

    @MainActor
    func updateCalendarIcon(
        in settings: Settings,
        for calendar: EKCalendar,
        to systemImageName: String
    ) {
        settings.calendarIconMap[
            calendar.calendarIdentifier
        ] = systemImageName

        safeSave("ModelContext+Settings updateCalendarIcon")
    }

    @MainActor
    func toggleCalendarVisibility(
        in settings: Settings,
        for calendar: EKCalendar
    ) {
        if settings.hiddenCalendarIds.contains(
            calendar.calendarIdentifier
        ) {
            settings.hiddenCalendarIds.remove(
                calendar.calendarIdentifier
            )
        } else {
            settings.hiddenCalendarIds.insert(
                calendar.calendarIdentifier
            )
        }

        safeSave("ModelContext+Settings toggleCalendarVisibility")
    }
}
