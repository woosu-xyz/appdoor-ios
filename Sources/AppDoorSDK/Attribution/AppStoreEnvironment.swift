//
//  AppStoreEnvironment.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation
#if canImport(StoreKit)
import StoreKit
#endif

/// Reads which App Store environment signed this build — StoreKit's
/// `AppTransaction.environment`, sent as its raw value: `Production` (App Store),
/// `Sandbox` (TestFlight and development-signed builds), `Xcode` (StoreKit
/// Testing in Xcode).
///
/// The install report carries it so the server doesn't count test installs as
/// Apple Search Ads installs — Apple's attribution API answers development
/// builds with a test payload (`attribution: true`, ids `1234567890`).
/// Apple documents a sign-in prompt only for `AppTransaction.refresh()`, which the
/// SDK never calls; `shared` is documented to throw when the transaction isn't
/// available or the user isn't signed in to the App Store, and may need the network.
enum AppStoreEnvironment {
    /// The environment's raw value, or nil when StoreKit can't say within
    /// `timeout` (offline first launch, not signed in, unsupported platform). Never throws.
    static func read(timeout: TimeInterval = 2) async -> String? {
        #if canImport(StoreKit)
        if #available(iOS 16.0, macOS 13.0, *) {
            return await TimedRead.string(timeout: timeout, label: "App Store environment") {
                // An unverified transaction still says which environment signed it — only
                // the classification of this install rides on it, not trust.
                switch try await AppTransaction.shared {
                case .verified(let transaction), .unverified(let transaction, _):
                    return transaction.environment.rawValue
                }
            }
        }
        #endif
        return nil
    }
}
