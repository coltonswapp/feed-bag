//
//  FeedBagGroup.swift
//

import Foundation

public enum FeedBagGroup {
    public static let identifier = "group.com.Swappfunc.feed-bag"
    public static var defaults: UserDefaults? {
        UserDefaults(suiteName: identifier)
    }
}
