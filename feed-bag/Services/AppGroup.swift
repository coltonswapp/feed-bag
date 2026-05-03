//
//  AppGroup.swift
//  feed-bag
//

import Foundation

enum AppGroup {
    static var id: String { FeedBagGroup.identifier }

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }
}
