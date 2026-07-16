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

/// How the caregiver primarily feeds — drives UI defaults (e.g. widget quick actions).
public enum FeedingMixMode: String, Codable, Hashable, Sendable, CaseIterable {
    case exclusiveBreast
    case exclusiveBottle
    case mixed
}

/// User-facing bottle volume display (persisted separately from canonical ML in logs).
public enum BottleVolumeDisplayUnit: String, Codable, Hashable, Sendable, CaseIterable {
    case milliliters
    /// US customary fluid ounce.
    case fluidOuncesUS

    public static func defaultFor(locale: Locale) -> BottleVolumeDisplayUnit {
        let ms = locale.measurementSystem
        if ms == .metric {
            return .milliliters
        }
        if ms == .us || ms == .uk {
            return .fluidOuncesUS
        }
        return .milliliters
    }

    public var summaryLabelShort: String {
        switch self {
        case .milliliters: return "mL"
        case .fluidOuncesUS: return "fl oz"
        }
    }

    /// Formatted volume shown in widgets and wherever only `Foundation` formatting is desired.
    public func format(volumeML: Double) -> String {
        let m = Measurement(value: volumeML, unit: UnitVolume.milliliters)
        switch self {
        case .milliliters:
            let v = m.converted(to: UnitVolume.milliliters).value
            if abs(v - round(v)) < 0.05 {
                return "\(Int(round(v))) mL"
            }
            return String(format: "%.1f mL", v)
        case .fluidOuncesUS:
            let oz = m.converted(to: UnitVolume.fluidOunces).value
            if abs(oz - round(oz * 2) / 2) < 0.06 {
                return String(format: "%.1f fl oz", round(oz * 2) / 2)
            }
            return String(format: "%.2f fl oz", oz)
        }
    }

    /// Converts a typed amount **in this display unit** into canonical milliliters for storage on `BabyLog`.
    public func canonicalVolumeML(fromDisplayedUserValue amount: Double) -> Double {
        switch self {
        case .milliliters:
            return amount
        case .fluidOuncesUS:
            return Measurement(value: amount, unit: UnitVolume.fluidOunces)
                .converted(to: UnitVolume.milliliters).value
        }
    }
}

/// Keys mirrored to the app group for widget / extension reads.
public enum FeedBagFeedingPrefs {
    public static let mixModeKey = "feedbag.feedingMixMode"
    public static let bottleVolumeUnitKey = "feedbag.bottleVolumeDisplayUnit"

    public static func readMixMode(defaults: UserDefaults?) -> FeedingMixMode {
        guard let raw = defaults?.string(forKey: mixModeKey),
            let mode = FeedingMixMode(rawValue: raw)
        else { return .exclusiveBreast }
        return mode
    }

    public static func readBottleVolumeUnit(defaults: UserDefaults?) -> BottleVolumeDisplayUnit? {
        guard let raw = defaults?.string(forKey: bottleVolumeUnitKey),
            let u = BottleVolumeDisplayUnit(rawValue: raw)
        else { return nil }
        return u
    }

    public static func writeMirrored(mixMode: FeedingMixMode, volumeUnit: BottleVolumeDisplayUnit) {
        guard let suite = FeedBagGroup.defaults else { return }
        suite.set(mixMode.rawValue, forKey: mixModeKey)
        suite.set(volumeUnit.rawValue, forKey: bottleVolumeUnitKey)
    }
}

/// After each ``LogStore`` persist the app writes these keys so the widget can confirm it sees the **same**
/// app-group `UserDefaults` + container folder as the host app (helps debug Simulator/extension mismatches).
public enum FeedBagWidgetSyncMarkers {
    public static let lastPersistUnixKey = "feedbag.sync.lastPersistUnix"
    public static let lastPersistLogCountKey = "feedbag.sync.lastPersistLogCount"
    public static let appGroupContainerUUIDKey = "feedbag.sync.appGroupContainerUUID"

    /// The `XXXXXXXX-...` folder under `…/Containers/Shared/AppGroup/` derived from `baby_logs.json`’s absolute path (or container root path + dummy file segment).
    public static func appGroupContainerUUID(fromPathContainingAppGroup path: String) -> String? {
        let parts = Array(path.split(separator: "/").map(String.init))
        guard let idx = parts.firstIndex(of: "AppGroup"), idx + 1 < parts.count else { return nil }
        return parts[idx + 1]
    }

    public static func noteLogsPersisted(logCount: Int, logsFilePath: String) {
        guard let defaults = FeedBagGroup.defaults else { return }
        defaults.set(Date().timeIntervalSince1970, forKey: lastPersistUnixKey)
        defaults.set(logCount, forKey: lastPersistLogCountKey)
        if let uuid = appGroupContainerUUID(fromPathContainingAppGroup: logsFilePath) {
            defaults.set(uuid, forKey: appGroupContainerUUIDKey)
        }
    }

    /// Flushes mirrored prefs so a widget timeline running immediately after persist can observe markers (helps Simulator).
    public static func synchronizeSuiteForCrossProcessReads() {
        FeedBagGroup.defaults?.synchronize()
    }
}

/// Breast timer session vs logged bottle intake.
public enum FeedingSessionKind: String, Codable, Hashable, Sendable {
    case breast
    case bottle
}

public enum BottleLiquidKind: String, Codable, Hashable, Sendable, CaseIterable {
    case breastMilk
    case formula
    case other

    public var summaryLabel: String {
        switch self {
        case .breastMilk: return "Breast milk"
        case .formula: return "Formula"
        case .other: return "Other"
        }
    }
}

public struct FeedingDetail: Hashable, Sendable {
    public var startTime: Date
    public var endTime: Date?
    public var leftBreastDuration: TimeInterval
    public var rightBreastDuration: TimeInterval
    public var startingSide: BreastSide
    public var currentSide: BreastSide
    public var sessionKind: FeedingSessionKind
    /// Canonical ml when `sessionKind == .bottle`.
    public var bottleVolumeML: Double?
    public var bottleLiquidKind: BottleLiquidKind?

    public init(
        startTime: Date,
        endTime: Date?,
        leftBreastDuration: TimeInterval,
        rightBreastDuration: TimeInterval,
        startingSide: BreastSide,
        currentSide: BreastSide,
        sessionKind: FeedingSessionKind = .breast,
        bottleVolumeML: Double? = nil,
        bottleLiquidKind: BottleLiquidKind? = nil
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.leftBreastDuration = leftBreastDuration
        self.rightBreastDuration = rightBreastDuration
        self.startingSide = startingSide
        self.currentSide = currentSide
        self.sessionKind = sessionKind
        self.bottleVolumeML = bottleVolumeML
        self.bottleLiquidKind = bottleLiquidKind
    }

    private enum CodingKeys: String, CodingKey {
        case startTime
        case endTime
        case leftBreastDuration
        case rightBreastDuration
        case startingSide
        case currentSide
        case sessionKind
        case bottleVolumeML
        case bottleLiquidKind
    }

}

extension FeedingDetail: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        startTime = try c.decode(Date.self, forKey: .startTime)
        endTime = try c.decodeIfPresent(Date.self, forKey: .endTime)
        leftBreastDuration = try c.decode(TimeInterval.self, forKey: .leftBreastDuration)
        rightBreastDuration = try c.decode(TimeInterval.self, forKey: .rightBreastDuration)
        startingSide = try c.decode(BreastSide.self, forKey: .startingSide)
        currentSide = try c.decode(BreastSide.self, forKey: .currentSide)
        var kind = try c.decodeIfPresent(FeedingSessionKind.self, forKey: .sessionKind) ?? .breast
        var ml = try c.decodeIfPresent(Double.self, forKey: .bottleVolumeML)
        var liq = try c.decodeIfPresent(BottleLiquidKind.self, forKey: .bottleLiquidKind)
        if kind == .bottle, ml == nil || ml! <= 0 {
            // Malformed payloads should not invalidate the entire log archive.
            kind = .breast
            ml = nil
            liq = nil
        }
        sessionKind = kind
        bottleVolumeML = ml
        bottleLiquidKind = liq
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(startTime, forKey: .startTime)
        try c.encodeIfPresent(endTime, forKey: .endTime)
        try c.encode(leftBreastDuration, forKey: .leftBreastDuration)
        try c.encode(rightBreastDuration, forKey: .rightBreastDuration)
        try c.encode(startingSide, forKey: .startingSide)
        try c.encode(currentSide, forKey: .currentSide)
        if sessionKind != .breast {
            try c.encode(sessionKind, forKey: .sessionKind)
        }
        try c.encodeIfPresent(bottleVolumeML, forKey: .bottleVolumeML)
        try c.encodeIfPresent(bottleLiquidKind, forKey: .bottleLiquidKind)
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
    /// When the feeding “finished” for recency widgets (breast ends at timer end or `endDate`).
    var feedingEndedAt: Date? {
        guard type == .feeding else { return nil }
        guard let d = feedingDetail else { return endDate ?? startDate }
        return d.endTime ?? endDate ?? startDate
    }

    var displayTitle: String {
        switch type {
        case .feeding:
            if feedingDetail?.sessionKind == .bottle {
                return "Bottle"
            }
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

    /// Breast-session wall time only; nil for bottles or unresolved sessions.
    nonisolated var totalFeedingDuration: TimeInterval? {
        guard type == .feeding, let d = feedingDetail, d.sessionKind == .breast else { return nil }
        let t = d.leftBreastDuration + d.rightBreastDuration
        return t > 0 ? t : nil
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

    /// Volume line for bottle rows in logs (caller supplies display unit from settings).
    func formattedBottleVolume(displayUnit: BottleVolumeDisplayUnit) -> String? {
        guard type == .feeding,
            feedingDetail?.sessionKind == .bottle,
            let ml = feedingDetail?.bottleVolumeML,
            ml > 0
        else { return nil }
        let s = displayUnit.format(volumeML: ml)
        return s
    }

    var isBreastFeedingLog: Bool {
        guard type == .feeding else { return false }
        return feedingDetail?.sessionKind != .bottle
    }

    var isBottleFeedingLog: Bool {
        guard type == .feeding else { return false }
        return feedingDetail?.sessionKind == .bottle
    }
}
