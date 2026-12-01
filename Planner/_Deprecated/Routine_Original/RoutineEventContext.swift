//
//  RoutineEventContext.swift
//  Planner
//
//  Created by Alex Green on 4/5/26.
//

import EventKit
import Foundation
import SwiftData
import SwiftDate
import SwiftUI

@Model
final class RoutineEventContext: EventDetails {

    var stableId: UUID = UUID()

    var title: String = ""
    var notes: String = ""
    var time: Date?

    var version: Double = 1.0

    // MARK: Children
    @Relationship(
        deleteRule: .cascade,
        inverse: \RoutineEvent.routineEventContext
    )
    var routineEvents: [RoutineEvent]?

    @Transient
    var draft: RoutineEventContext?

    init() {}

    // MARK: Create a draft.
    required init(draftOf source: RoutineEventContext) {
        stableId = source.stableId
        title = source.title
        notes = source.notes
    }
    
    @MainActor
    func syncDraft() {
        guard let draft else { return }

        draft.title = title
        draft.notes = notes
        draft.time = time
    }
    
    @MainActor
    func commitDraft() {
        guard let draft else { return }

        title = draft.title.trimmed
        notes = draft.notes.trimmed
        time = draft.time
    }
}

// MARK: - Extension Helpers

extension RoutineEventContext {
    var safeRoutineEvents: [RoutineEvent] {
        routineEvents ?? []
    }

    var weekdays: Set<Weekday> {
        Set(
            safeRoutineEvents.compactMap { routineEvent in
                guard let routine = routineEvent.routine else {
                    return nil
                }

                return Weekday(rawValue: routine.weekdayRawValue)
            }
        )
    }

    func routineEvent(for routine: Routine) -> RoutineEvent? {
        safeRoutineEvents.first(where: {
            $0.routine === routine
        })
    }

    func date(on startOfDay: DateInRegion) -> Date? {
        guard let time else {
            return nil
        }

        let utcTime = DateInRegion(time, region: .UTC)

        let dateInRegion = DateInRegion(
            year: startOfDay.year,
            month: startOfDay.month,
            day: startOfDay.day,
            hour: utcTime.hour,
            minute: utcTime.minute,
            second: 0,
            region: startOfDay.region
        )

        return dateInRegion.date
    }
}
