//
//  RoutineEventVersion+Predicates.swift
//  Planner
//
//  Created by Alex Green on 11/30/26.
//

import SwiftUI

extension RoutineEventVersion {
    /// Every version active on the given day, on any weekday.
    /// Note: Weekdays are filtered in memory.
    static func versions(
        activeOn datestamp: String
    ) -> Predicate<RoutineEventVersion> {
        #Predicate<RoutineEventVersion> { version in
            if version.startDatestamp > datestamp {
                return false
            } else if let endDatestamp = version.endDatestamp {
                return datestamp < endDatestamp
            } else {
                return true
            }
        }
    }
}
