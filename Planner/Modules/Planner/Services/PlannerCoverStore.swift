//
//  PlannerCoverStore.swift
//  Planner
//
//  Created by Alex Green on 2/28/26.
//

import Combine
import SwiftUI

@MainActor
final class PlannerCoverStore: ObservableObject {
    
    init(settings: Settings) {
        opensTodayOnLaunch = settings.homepage == .today
    }

    @Published var context: PlannerCoverContext?

    /// Whether today's planner opens as a cover at launch (the "Today" homepage).
    /// Note: A cover rather than a view layered over the tabs, so closing it zooms back into today's
    /// cell like any other planner.
    let opensTodayOnLaunch: Bool

    /// Whether today's cell (in the calendar or the planner list) has appeared. The launch cover only
    /// targets it once it has, since the zoom uses the cell's position from when it was targeted.
    @Published private(set) var isTodaySourceReady = false

    func markTodaySourceReady() {
        guard !isTodaySourceReady else { return }
        isTodaySourceReady = true
    }
}
