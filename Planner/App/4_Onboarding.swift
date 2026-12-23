//
//  4_Onboarding.swift
//  Planner
//
//  Created by Alex Green on 7/10/26.
//

import Combine
import Contacts
import EventKit
import SwiftData
import SwiftUI

struct OnboardingView: View {
    private let settings: Settings

    init(
        locationService: LocationService,
        settings: Settings
    ) {
        self.settings = settings

        var screens: [OnboardingScreen] = [OnboardingScreen.welcome]

        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            screens.append(.calendar)
        }

        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined
            && EKEventStore.authorizationStatus(for: .event) != .denied
        {
            screens.append(.contacts)
        }

        if locationService.locationManager.authorizationStatus == .notDetermined
        {
            screens.append(.location)
        }

        if settings.homeLocation == nil {
            screens.append(.home)
        }

        screens.append(.complete)

        self._isOnboarding = State(initialValue: screens.count > 2)
        self._screens = State(initialValue: screens)
    }

    @AppStorage("lastCleansedMonthstamp") var lastCleansedMonthstamp: String =
        ""

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var calendarService: CalendarService
    @EnvironmentObject private var plannerListService: PlannerListService
    @EnvironmentObject private var todayService: TodayService

    @State private var isOnboarding: Bool
    @State private var onboardingIndex: Int = 0

    @State private var screens: [OnboardingScreen]

    // MARK: - Body

    var body: some View {
        ZStack {
            if isOnboarding {
                ZStack {
                    ForEach(
                        Array(screens.enumerated()),
                        id: \.element
                    ) { index, screen in
                        onboardingScreen(screen, index: index)
                            .opacity(index == onboardingIndex ? 1 : 0)
                            .offset(
                                x: index == onboardingIndex
                                    ? 0 : index < onboardingIndex ? -800 : 200
                            )
                    }
                }
            } else {
                RootTabView(settings: settings)
                    .transition(.scale)
            }
        }

        // MARK: App Launch

        .task {
            // Let the first frame render before doing heavy storage work.
            try? await Task.sleep(for: .seconds(0.5))

            // Order matters — each step relies on the one before it.
            migrateLegacyRoutines()
            carryOverFlaggedEvents()
            migrateLegacyEkEvents()
            cleanseStorage()

            // Repeat the steps for the data each import brings in. This also covers the steps
            // skipped above when the app launches mid-import.
            for await _ in CloudSyncMonitor.shared.importsSettled.values {
                migrateLegacyRoutines()
                carryOverFlaggedEvents()
                migrateLegacyEkEvents()
            }
        }

        // MARK: App Foregrounded
        
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }

            calendarService.refreshAccess()

            // Re-search if a query is set.
            if plannerListService.activeQuery != nil {
                plannerListService.loadPlannerList()
            }
        }

        // MARK: Midnight

        .onChange(of: todayService.todaystamp) { _, _ in
            plannerListService.loadPlannerList()
            carryOverFlaggedEvents()
        }

        // MARK: Calendar Access Changed

        .onChange(of: calendarService.hasCalendarAccess) { _, _ in
            migrateLegacyEkEvents()
        }
    }

    // MARK: - View Builders

    @ViewBuilder
    private func onboardingScreen(_ screen: OnboardingScreen, index: Int)
        -> some View
    {
        let isActive = isOnboarding && index == onboardingIndex

        switch screen {
        case .welcome:
            WelcomeOnboardingView(
                isActive: isActive,
                openNextScreen: handleScreenCompletion
            )
        case .calendar:
            CalendarOnboardingView(
                screens: $screens,
                isActive: isActive,
                openNextScreen: handleScreenCompletion
            )
        case .contacts:
            ContactsOnboardingView(
                isActive: isActive,
                openNextScreen: handleScreenCompletion
            )
        case .location:
            LocationOnboardingView(
                isActive: isActive,
                openNextScreen: handleScreenCompletion
            )
        case .home:
            HomeOnboardingView(
                isActive: isActive,
                settings: settings,
                openNextScreen: handleScreenCompletion
            )
        case .complete:
            OnboardingCompleteView(
                isActive: isActive,
                openNextScreen: handleScreenCompletion
            )
        }
    }

    // MARK: - Functions

    private func handleScreenCompletion() {
        if onboardingIndex == screens.count - 1 {
            withAnimation(.linear) {
                isOnboarding = false
            }
            return
        }

        withAnimation {
            onboardingIndex += 1
        }
    }

    // MARK: - Lifecycle Steps

    /// Must run before flagged events are carried over, so migrated flagged routine events are
    /// carried too. Must also run before the calendar migration, so calendar-linked routine
    /// copies are detached first.
    private func migrateLegacyRoutines() {
        // Note: Skipped mid-import. Migrating a routine event deletes its legacy records, so any
        // weekdays that haven't arrived yet would be lost.
        guard !CloudSyncMonitor.shared.isImporting else { return }

        modelContext.migrateLegacyRoutines(
            todayStartOfDay: todayService.todayStartOfDay,
            settings: settings
        )
    }

    private func carryOverFlaggedEvents() {
        modelContext.carryOverFlaggedEvents(
            todayService: todayService,
            ekEventStore: calendarService.ekEventStore
        )
    }

    /// Must run before the planners load, so the migrated states keep their order.
    /// Note: Skips itself until full calendar access is granted.
    private func migrateLegacyEkEvents() {
        // Note: Skipped mid-import along with the routine migration, which must run first.
        guard !CloudSyncMonitor.shared.isImporting else { return }

        modelContext.migrateLegacyEkEventPlannerEvents(
            ekEventStore: calendarService.ekEventStore
        )
    }

    /// Runs at most once a month.
    private func cleanseStorage() {
        // Note: Skipped mid-import, when a routine series could look ended only because its newer
        // versions haven't arrived yet. It runs on a later launch instead.
        guard lastCleansedMonthstamp != todayService.todaystamp.monthstamp,
            !CloudSyncMonitor.shared.isImporting
        else {
            return
        }

        lastCleansedMonthstamp = todayService.todaystamp.monthstamp

        modelContext.deleteStaleData(
            minStartOfDay: todayService.minStartOfDay,
            maxStartOfDay: todayService.maxStartOfDay,
            calendarStore: calendarService.calendarStore
        )

        modelContext.safeSave("Onboarding cleanseStorage")
    }
}
