//
//  FeedBagWidgetDiagnostics.swift
//  Shared — OSLog diagnostics for widget data / persistence (feed-bag target + widgets extension).
//
//  Console.app: subsystem `com.Swappfunc.feed-bag`, category `WidgetData`.
//

import os

public enum FeedBagDiag {
    public static let log = Logger(
        subsystem: "com.Swappfunc.feed-bag",
        category: "WidgetData"
    )
}
