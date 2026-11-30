//
//  DatestampRanged.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation

/// A versioned record that applies to a half-open range of days: `[startDatestamp, endDatestamp)`.
///
/// Records are never rewritten once they have applied to a past day. Instead, the record is ended
/// today and a new record starts today ("version splitting"), so past planners keep showing
/// exactly what they showed at the time.
protocol DatestampRanged: AnyObject {
    /// The first day the record applies to.
    var startDatestamp: String { get set }

    /// The first day the record no longer applies to. Nil when the record applies indefinitely.
    var endDatestamp: String? { get set }
}

// MARK: - Extension Helpers

extension DatestampRanged {
    func isActive(on datestamp: String) -> Bool {
        guard startDatestamp <= datestamp else {
            return false
        }

        guard let endDatestamp else {
            return true
        }

        return datestamp < endDatestamp
    }

    /// True when editing the record today would change a past day, so the edit must
    /// be made on a new record instead.
    func requiresSplit(toEditOn todaystamp: String) -> Bool {
        startDatestamp < todaystamp
    }
}
