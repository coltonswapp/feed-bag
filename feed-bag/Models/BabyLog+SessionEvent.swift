//
//  BabyLog+SessionEvent.swift
//  feed-bag
//

import Foundation

extension BabyLog {
    var asSessionEvent: SessionEvent {
        SessionEvent(id: id, title: type.rawValue, startDate: startDate, endDate: endDate)
    }
}
