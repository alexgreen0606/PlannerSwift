//
//  RoutineEventPlannerState+Predicates.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import SwiftDate
import SwiftUI

extension RoutineEventPlannerState {
    /// Every state that may be shown in the given planner: occurrences generated on the day,
    /// and customized occurrences that were moved into the day.
    ///
    /// Note: Includes occurrences generated on the day that were moved out of it.
    /// Filter in memory with `belongs(to:)`.
    static func plannerStates(
        on startOfDay: DateInRegion
    ) -> Predicate<RoutineEventPlannerState> {
        let plannerStart = startOfDay.date
        let plannerEnd = (startOfDay + 1.days).date
        let plannerDatestamp = startOfDay.datestamp

        return #Predicate<RoutineEventPlannerState> { state in
            if state.originDatestamp == plannerDatestamp {
                return true
            } else if !state.isCustomized {
                return false
            } else if let time = state.time {
                return time >= plannerStart && time < plannerEnd
            } else if let datestamp = state.datestamp {
                return datestamp == plannerDatestamp
            } else {
                return false
            }
        }
    }

    /// Customized, visible occurrences that may land within a range of planners (ex: a calendar
    /// month grid, or search bounds). Generic occurrences are never fetched.
    /// Note: States are bucketed into each planner's 24-hour window afterwards.
    static func customizedStates(
        start: Date,
        end: Date,
        minDatestamp: String,
        maxDatestamp: String
    ) -> Predicate<RoutineEventPlannerState> {
        #Predicate<RoutineEventPlannerState> { state in
            if !state.isCustomized
                || state.isRemoved
                || state.ekEventExternalIdentifier != nil
                || state.series == nil
            {
                return false
            } else if let time = state.time {
                return time >= start && time < end
            } else if let datestamp = state.datestamp {
                return datestamp >= minDatestamp && datestamp <= maxDatestamp
            } else {
                return state.originDatestamp >= minDatestamp
                    && state.originDatestamp <= maxDatestamp
            }
        }
    }

    /// Flagged, incomplete occurrences generated before today.
    /// Note: Customized occurrences may have moved to today or later. Filter in memory.
    static func carryOverStates(
        todaystamp: String
    ) -> Predicate<RoutineEventPlannerState> {
        #Predicate<RoutineEventPlannerState> { state in
            state.isFlagged
                && !state.isCompleted
                && !state.isRemoved
                && state.ekEventExternalIdentifier == nil
                && state.originDatestamp < todaystamp
        }
    }

    /// The states of occurrences that were converted into the given calendar event.
    static func convertedStates(
        externalIdentifier: String
    ) -> Predicate<RoutineEventPlannerState> {
        let externalIdentifier: String? = externalIdentifier

        return #Predicate<RoutineEventPlannerState> { state in
            state.ekEventExternalIdentifier == externalIdentifier
        }
    }
}
