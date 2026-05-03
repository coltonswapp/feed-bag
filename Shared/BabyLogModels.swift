//
//  BabyLogModels.swift
//  Shared: app + widget extension
//

import Foundation

public enum BreastSide: String, Codable, Hashable, Sendable, CaseIterable {
    case left
    case right

    public var shortLabel: String {
        switch self {
        case .left: return "L"
        case .right: return "R"
        }
    }

    /// Shown on feed log rows so the first side is obvious at a glance.
    public var feedListStartingPhrase: String {
        switch self {
        case .left: return "Left first"
        case .right: return "Right first"
        }
    }
}

public enum LogType: String, Codable, CaseIterable, Sendable {
    case feeding
    case diaper
    case bath
}

public enum DiaperType: String, Codable, Hashable, Sendable {
    case wet
    case dirty
    case both
}

public struct FeedingDetail: Codable, Hashable, Sendable {
    public var startTime: Date
    public var endTime: Date?
    public var leftBreastDuration: TimeInterval
    public var rightBreastDuration: TimeInterval
    public var startingSide: BreastSide
    public var currentSide: BreastSide

    public init(
        startTime: Date,
        endTime: Date?,
        leftBreastDuration: TimeInterval,
        rightBreastDuration: TimeInterval,
        startingSide: BreastSide,
        currentSide: BreastSide
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.leftBreastDuration = leftBreastDuration
        self.rightBreastDuration = rightBreastDuration
        self.startingSide = startingSide
        self.currentSide = currentSide
    }
}

public struct DiaperDetail: Codable, Hashable, Sendable {
    public var type: DiaperType
    public init(type: DiaperType) {
        self.type = type
    }
}

public struct BabyLog: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var type: LogType
    public var startDate: Date
    public var endDate: Date?
    public var notes: String?
    public var feedingDetail: FeedingDetail?
    public var diaperDetail: DiaperDetail?

    public init(
        id: String = UUID().uuidString,
        type: LogType,
        startDate: Date,
        endDate: Date? = nil,
        notes: String? = nil,
        feedingDetail: FeedingDetail? = nil,
        diaperDetail: DiaperDetail? = nil
    ) {
        self.id = id
        self.type = type
        self.startDate = startDate
        self.endDate = endDate
        self.notes = notes
        self.feedingDetail = feedingDetail
        self.diaperDetail = diaperDetail
    }
}

public extension BabyLog {
    var displayTitle: String {
        switch type {
        case .feeding:
            return "Feeding"
        case .diaper:
            guard let d = diaperDetail else { return "Diaper" }
            switch d.type {
            case .wet: return "Wet diaper"
            case .dirty: return "Dirty diaper"
            case .both: return "Wet & Poopy"
            }
        case .bath:
            return "Bath"
        }
    }

    /// Short subtype for list trailing (diaper rows only).
    var diaperListTrailingText: String? {
        guard type == .diaper, let d = diaperDetail else { return nil }
        switch d.type {
        case .wet: return "Wet"
        case .dirty: return "Poopy"
        case .both: return "Wet & Poopy"
        }
    }

    var totalFeedingDuration: TimeInterval? {
        guard type == .feeding, let d = feedingDetail else { return nil }
        return d.leftBreastDuration + d.rightBreastDuration
    }

    var formattedDuration: String? {
        guard let total = totalFeedingDuration, total > 0 else { return nil }
        let t = Int(total.rounded())
        let h = t / 3600
        let m = (t % 3600) / 60
        let s = t % 60
        if h > 0 {
            return m > 0 ? "\(h)h \(m)m" : "\(h)h"
        }
        if m > 0 {
            return s > 0 ? "\(m)m \(s)s" : "\(m)m"
        }
        return "\(s)s"
    }
}
