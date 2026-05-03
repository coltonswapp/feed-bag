//
//  SessionEvent.swift
//
//  Minimal event model consumed by NNCompactCalendarView. Only `startDate`
//  is used by the calendar (for bucketing event indicator dots by day).
//  Add any additional fields your app needs.
//

import Foundation

struct SessionEvent: Hashable, Codable {
    let id: String
    var title: String
    var startDate: Date
    var endDate: Date

    init(id: String = UUID().uuidString,
         title: String,
         startDate: Date,
         endDate: Date? = nil) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate ?? startDate.addingTimeInterval(3600)
    }
}
