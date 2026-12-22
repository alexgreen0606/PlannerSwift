//
//  syncAppIconWithSettings.swift
//  Planner
//
//  Created by Alex Green on 4/4/26.
//

import SwiftUI

/// Switches the app icon to the accent color's. Only call this when the user picks an accent color,
/// since iOS shows an alert for every icon change.
///
/// Note: iOS picks each icon's light or dark background from the Home Screen icon appearance.
func syncAppIconWithSettings(accentColor: AccentColor) {
    guard UIApplication.shared.supportsAlternateIcons else { return }

    // Note: Blue is the primary icon.
    let alternateIconName: String? = accentColor == .blue ? nil : accentColor.rawValue

    guard UIApplication.shared.alternateIconName != alternateIconName else { return }

    UIApplication.shared.setAlternateIconName(alternateIconName)
}
