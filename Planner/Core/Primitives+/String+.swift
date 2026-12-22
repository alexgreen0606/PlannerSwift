//
//  String+.swift
//  Planner
//
//  Created by Alex Green on 5/14/26.
//

import SwiftDate
import SwiftUI

nonisolated extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
