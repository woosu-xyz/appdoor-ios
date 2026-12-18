//
//  StorageKeys.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation

/// UserDefaults keys used by the SDK
enum StorageKeys {
    /// Prefix for all AppDoor SDK keys
    private static let prefix = "app.appdoor.sdk"

    /// Install ID key
    static let installId = "\(prefix).installId"

    /// Install data key (DeepLinkData JSON)
    static let installData = "\(prefix).installData"

    /// Install source key (InstallSource JSON)
    static let installSource = "\(prefix).installSource"

    /// First launch flag key
    static let firstLaunch = "\(prefix).firstLaunch"

    /// Launches spent delivering Apple's share the first launch couldn't read —
    /// the AdServices token and/or the App Store environment (Int). Absent when
    /// nothing is owed. (The key's name predates the environment; SDK 2.2.0 wrote it.)
    static let deferredAppleAdsTokenAttempts = "\(prefix).deferredAppleAdsTokenAttempts"

    /// Which parts of Apple's share are still owed (`DeferredAppleShare` raw value,
    /// SDK 2.2.1+). Absent alongside an attempts count means SDK 2.2.0 wrote the
    /// debt without saying which part — both are owed.
    static let deferredAppleShare = "\(prefix).deferredAppleShare"

    /// Active last-click attribution context key (ActiveAttribution JSON)
    static let attribution = "\(prefix).attribution"
}
