//
//  Date+EndOfDay.swift
//
//  Calendar.endOfDay(for:) is required by NNCompactCalendarView for
//  inclusive range-end comparisons.
//

import Foundation

extension Calendar {
    func endOfDay(for date: Date) -> Date {
        return self.date(bySettingHour: 23, minute: 59, second: 59, of: date) ?? date
    }
}
