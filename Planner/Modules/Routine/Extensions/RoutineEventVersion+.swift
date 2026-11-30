//
//  RoutineEventVersion+.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation
import SwiftDate

extension RoutineEventVersion {
    var weekdays: Set<Weekday> {
        get {
            Set(weekdayRawValues.compactMap(Weekday.init(rawValue:)))
        }
        set {
            // Note: Sorted so equal sets always store equal arrays.
            weekdayRawValues = newValue.sorted { $0.index < $1.index }
                .map(\.rawValue)
        }
    }

    func includes(_ weekday: Weekday) -> Bool {
        weekdayRawValues.contains(weekday.rawValue)
    }

    /// The version's wall-clock time placed on the given day, in the day's time zone.
    /// Nil when the version is untimed.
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
