//
//  EkEventPlannerStateLoader.swift
//  Planner
//
//  Created by Alex Green on 11/22/26.
//

import EventKit
import SwiftData
import SwiftDate
import SwiftUI

/// Pairs each calendar event with its persisted Planner state (if any).
struct EkEventPlannerStateLoaderView<Content: View>: View {
    private let ekEvents: [EKEvent]
    private let startOfDay: DateInRegion?
    private let content: ([PlannerItem]) -> Content

    init(
        ekEvents: [EKEvent],
        /// The planner the items are listed in. Nil outside a planner list.
        startOfDay: DateInRegion?,
        matching: EkEventPlannerStateMatching = .exactOccurrences,
        @ViewBuilder content: @escaping ([PlannerItem]) -> Content
    ) {
        self.ekEvents = ekEvents
        self.startOfDay = startOfDay
        self.content = content

        let predicate: Predicate<EkEventPlannerState> =
            switch matching {
            case .exactOccurrences:
                EkEventPlannerState.matching(ekEvents: ekEvents)
            case .externalIdentifiers:
                EkEventPlannerState.matching(
                    externalIdentifiers: Array(
                        Set(
                            ekEvents.compactMap(
                                \.calendarItemExternalIdentifier
                            )
                        )
                    )
                )
            }

        _states = Query(filter: predicate)
    }

    @Query private var states: [EkEventPlannerState]

    private var items: [PlannerItem] {
        let statesByExternalIdentifier = Dictionary(
            grouping: states,
            by: \.externalIdentifier
        )

        return ekEvents.compactMap { ekEvent in
            let state = statesByExternalIdentifier[
                ekEvent.calendarItemExternalIdentifier
            ]?.first {
                $0.recurrenceOccurrenceDate == ekEvent.occurrenceDate
            }

            return PlannerItem(
                ekEvent: ekEvent,
                state: state,
                startOfDay: startOfDay
            )
        }
    }

    // MARK: - Body

    var body: some View {
        content(items)
    }
}
