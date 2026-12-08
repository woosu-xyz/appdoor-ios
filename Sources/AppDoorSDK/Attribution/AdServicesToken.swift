//
//  AdServicesToken.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation
#if canImport(AdServices)
import AdServices
#endif

/// Reads Apple's AdServices attribution token.
///
/// The token goes to the AppDoor server with the install report; the server
/// exchanges it with Apple's attribution API (https://api-adservices.apple.com/api/v1/)
/// and classifies the install as `apple_search_ads` when Apple attributes it.
/// It needs no ATT consent and is not fingerprinting. Each token lives for 24
/// hours from when it's read. Reading needs the internet (Apple:
/// `AAAttributionError.Code.networkError`), so a first launch that can't read it
/// within 2 seconds sends the install without it and the SDK delivers a fresh
/// token afterwards (`AttributionManager.sendDeferredAppleAdsToken()`).
enum AdServicesToken {
    /// The token, or nil where it isn't available (Simulator, no network,
    /// unsupported platform) or when it takes longer than `timeout`. Never throws.
    /// Runs off the current task — the call can block.
    static func read(timeout: TimeInterval = 2) async -> String? {
        #if canImport(AdServices)
        if #available(iOS 14.3, macOS 11.1, *) {
            return await TimedRead.string(timeout: timeout, label: "AdServices token") {
                try AAAttribution.attributionToken()
            }
        }
        #endif
        return nil
    }
}
