//
//  String+DatestampFormat.swift
//  Planner
//
//  Created by Alex Green on 5/14/26.
//

import Foundation
import SwiftDate

nonisolated extension String {
    private func formatted(
        _ format: String
    ) -> String {
        guard let date else { return "" }

        return
            DatestampFormatter
            .formatter(format: format)
            .string(from: date)
    }

    // MARK: - Base Formats

    /// Example: "6.calendar"
    var calendarSymbolName: String {
        "\(Int(suffix(2)) ?? 0).calendar"
    }

    /// Example: "2000-12"
    var monthstamp: String {
        String(prefix(7))
    }

    /// Example: "2000"
    var year: String {
        String(prefix(4))
    }

    /// Example: "06"
    var monthDigit: String {
        split(separator: "-")[1].description
    }

    /// Example: "06"
    var dayDigit: Int? {
        Int(suffix(2))
    }

    /// Example: "June"
    var month: String {
        DatestampFormatter.date(
            from: monthstamp,
            format: "yyyy-MM",
            region: Region(calendar: Calendars.gregorian)
        )?.toFormat("MMMM") ?? ""
    }

    /// Example: "Tuesday"
    var weekday: String {
        formatted("EEEE")
    }

    /// True when the datestamp lands on a Saturday or Sunday.
    var isWeekend: Bool {
        // Note: Reads the weekday from date components rather than formatting its name,
        // since this runs for every calendar cell.
        let calendar = Calendar.gregorian

        guard let dateComponents,
            let date = calendar.date(from: dateComponents)
        else {
            return ["Saturday", "Sunday"].contains(weekday)
        }

        // Note: 1 is Sunday and 7 is Saturday.
        return [1, 7].contains(calendar.component(.weekday, from: date))
    }

    /// Example: "June 6"
    var dateWithoutYear: String {
        formatted("MMMM d")
    }
    
    /// Example: "June 2027"
    var dateWithoutDay: String {
        formatted("MMMM yyyy")
    }

    /// Example: "June 6, 2000"
    var dateWithYear: String {
        formatted("MMMM d, yyyy")
    }

    /// Example: "June 6", "June 6, 2000"
    func dateLabel(todaystamp: String) -> String {
        year == todaystamp.year ? dateWithoutYear : dateWithYear
    }
    
    /// Example: "June", "June 2000"
    func monthLabel(todaystamp: String) -> String {
        year == todaystamp.year ? month : dateWithoutDay
    }

    // MARK: - Concise Variants

    /// Example: "TUE"
    var conciseWeekday: String {
        formatted("EEE").uppercased()
    }

    /// Example: "Jun"
    var conciseMonth: String {
        formatted("MMM")
    }

    /// Example: "Jun 6"
    var conciseDateWithoutYear: String {
        formatted("MMM d")
    }

    /// Example: "Jun 6, 2000"
    var conciseDateWithYear: String {
        formatted("MMM d, yyyy")
    }

    /// Example: "Jun 6", "Jun 6, 2000"
    func conciseDateLabel(todaystamp: String) -> String {
        year == todaystamp.year ? conciseDateWithoutYear : conciseDateWithYear
    }
}
