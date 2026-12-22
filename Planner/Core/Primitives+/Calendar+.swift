//
//  Calendar+.swift
//  Planner
//
//  Created by Alex Green on 11/29/26.
//

import Foundation

extension Calendar {
    /// A shared Gregorian calendar, so hot paths don't construct a new one on every call.
    ///
    /// `Calendar` is a value type: code that changes it (such as its time zone) gets its own copy.
    nonisolated static let gregorian = Calendar(identifier: .gregorian)
}
