//
//  Settings.swift
//  Planner
//
//  Created by Alex Green on 1/4/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

@Model
class Settings {

    /// Used to pick which copy survives deduplication. See `Deduplicatable`.
    var createdAt: Date = Date.distantPast

    /// Homepage rawValue
    var homepageRawValue: String = Homepage.thisWeek.rawValue

    var showListDividers: Bool = true

    /// ToggleTransitionDuration rawValue
    var toggleTransitionDurationRawValue: String = ToggleTransitionDuration
        .oneSecond.rawValue

    /// Maps calendar IDs to system image names.
    var calendarIconMap: [String: String] = [:]

    /// Set of calendar IDs to exclude from planners.
    var hiddenCalendarIds: Set<String> = []

    // MARK: Sibling
    /// Planners default to this location, else the current device location is used (not recommended).
    var homeLocation: Location?

    init() {
        createdAt = Date()
    }
}

extension Settings: nonisolated Deduplicatable {}

// MARK: - Extension Helpers

extension Settings {

    var homeRegion: Region {
        homeLocation?.region ?? .gregorianLocal
    }

    var homepage: Homepage {
        get {
            Homepage(rawValue: homepageRawValue) ?? .thisWeek
        }
        set {
            homepageRawValue = newValue.rawValue
        }
    }

    var toggleTransitionDuration: ToggleTransitionDuration {
        get {
            ToggleTransitionDuration(rawValue: toggleTransitionDurationRawValue)
                ?? .oneSecond
        }
        set {
            toggleTransitionDurationRawValue = newValue.rawValue
        }
    }

    var homeLocationLabel: String {
        homeLocation?.name ?? "Current Location"
    }

    var homeLocationIconConfig: IconConfig {
        IconConfig(
            name: homeLocation != nil ? "house" : "location"
        )
    }

    func isCalendarHidden(calendarId: String) -> Bool {
        hiddenCalendarIds.contains(
            calendarId
        )
    }

    func ensureDefaultCalendarIcon(calendar: EKCalendar) {
        let calendarIdentifier = calendar.calendarIdentifier

        guard calendarIconMap[calendarIdentifier] == nil else {
            return
        }

        // Default birthday calendar to cake icon.
        if calendar.type == .birthday {
            calendarIconMap[calendarIdentifier] =
                "birthday.cake.fill"
        }

        // Default holiday calendar to globe icon.
        if calendar.title.localizedCaseInsensitiveContains("holiday") {
            calendarIconMap[calendarIdentifier] = "globe.americas.fill"
        }
    }
}
