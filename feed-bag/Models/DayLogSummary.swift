//
//  DayLogSummary.swift
//  feed-bag
//

import Foundation

/// Aggregates for one calendar day's persisted logs (same scope as `LogStore.logs(for:)`).
struct DayLogSummary: Equatable {
  var feedingCount: Int
  var diaperCount: Int
  /// Sum of all feeding durations (seconds); zero when no feedings.
  var totalFeedingDuration: TimeInterval
  /// Mean of `BabyLog.totalFeedingDuration` where `> 0`; `nil` if none.
  var averageFeedingDuration: TimeInterval?
  /// Mean gap between consecutive feeding **start** times (oldest → newest); `nil` if fewer than two feedings.
  var averageTimeBetweenFeedings: TimeInterval?

  static func make(from logs: [BabyLog]) -> DayLogSummary {
    let feedings = logs.filter { $0.type == .feeding }
    let durations = feedings.compactMap { $0.totalFeedingDuration }.filter { $0 > 0 }
    let totalDuration = durations.reduce(0, +)
    let avgDuration: TimeInterval? =
      durations.isEmpty ? nil : totalDuration / Double(durations.count)

    let sortedByStart = feedings.sorted { $0.startDate < $1.startDate }
    let avgGap: TimeInterval?
    if sortedByStart.count < 2 {
      avgGap = nil
    } else {
      var gaps: [TimeInterval] = []
      gaps.reserveCapacity(sortedByStart.count - 1)
      for i in 1..<sortedByStart.count {
        gaps.append(sortedByStart[i].startDate.timeIntervalSince(sortedByStart[i - 1].startDate))
      }
      avgGap = gaps.reduce(0, +) / Double(gaps.count)
    }

    return DayLogSummary(
      feedingCount: feedings.count,
      diaperCount: logs.filter { $0.type == .diaper }.count,
      totalFeedingDuration: totalDuration,
      averageFeedingDuration: avgDuration,
      averageTimeBetweenFeedings: avgGap
    )
  }
}
