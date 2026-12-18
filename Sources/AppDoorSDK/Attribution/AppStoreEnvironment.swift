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

/// What one read of the App Store environment found: the environment, or why
/// there is none.
struct AppStoreEnvironmentRead: Equatable, Sendable {
    /// `AppTransaction.environment` raw value — `Production`, `Sandbox`, `Xcode`
    let environment: String?
    /// Why StoreKit gave no environment: `timeout`, or the error it threw as
    /// `StoreKitError.<case>` / domain and code (no messages). Nil when read.
    let failure: String?

    static func read(_ environment: String) -> AppStoreEnvironmentRead {
        AppStoreEnvironmentRead(environment: environment, failure: nil)
    }

    static func failed(_ failure: String) -> AppStoreEnvironmentRead {
        AppStoreEnvironmentRead(environment: nil, failure: String(failure.prefix(200)))
    }

    static let timedOut = failed("timeout")
}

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
///
/// StoreKit is asked once per launch. Every caller waits on that one call within
/// its own timeout: the first launch's report gives it 2 seconds, the deferred
/// delivery right after waits longer on the same call instead of asking again —
/// a second `AppTransaction.shared` while the first is in flight, or right after
/// it failed, has been seen failing within a millisecond (StoreKit throttles it).
/// A launch that gets no environment leaves it to the next launch.
enum AppStoreEnvironment {
    /// The environment, or why there is none (`timeout` when StoreKit hasn't
    /// answered within `timeout` — it keeps going for the next caller). Never throws.
    static func read(timeout: TimeInterval) async -> AppStoreEnvironmentRead {
        if #available(iOS 13.0, macOS 10.15, *) {
            return await launchRead.value(timeout: timeout) ?? .timedOut
        }
        return .failed("unsupported")
    }

    @available(iOS 13.0, macOS 10.15, *)
    private static let launchRead = SharedRead<AppStoreEnvironmentRead> { await askStoreKit() }

    private static func askStoreKit() async -> AppStoreEnvironmentRead {
        #if canImport(StoreKit)
        if #available(iOS 16.0, macOS 13.0, *) {
            do {
                // An unverified transaction still says which environment signed it — only
                // the classification of this install rides on it, not trust.
                switch try await AppTransaction.shared {
                case .verified(let transaction), .unverified(let transaction, _):
                    let environment = transaction.environment.rawValue
                    return environment.isEmpty ? .failed("empty environment") : .read(environment)
                }
            } catch {
                AppDoorLogger.log("App Store environment unavailable: \(error)")
                return .failed(describe(error))
            }
        }
        #endif
        return .failed("unsupported")
    }

    /// A short, message-free name for what StoreKit threw — `StoreKitError.<case>`
    /// with the URL or system error under it, or the error's domain and code (and
    /// its underlying error's). Messages are left out: they're localized and can
    /// carry URLs.
    static func describe(_ error: Error) -> String {
        #if canImport(StoreKit)
        if #available(iOS 15.0, macOS 12.0, *), let storeKitError = error as? StoreKitError {
            switch storeKitError {
            case .unknown: return "StoreKitError.unknown"
            case .userCancelled: return "StoreKitError.userCancelled"
            case .networkError(let urlError): return "StoreKitError.networkError · \(domainAndCode(urlError))"
            case .systemError(let underlying): return "StoreKitError.systemError · \(domainAndCode(underlying))"
            case .notAvailableInStorefront: return "StoreKitError.notAvailableInStorefront"
            case .notEntitled: return "StoreKitError.notEntitled"
            default: return domainAndCode(storeKitError)
            }
        }
        #endif
        return domainAndCode(error)
    }

    private static func domainAndCode(_ error: Error) -> String {
        let nsError = error as NSError
        var name = "\(nsError.domain) \(nsError.code)"
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            name += " · \(underlying.domain) \(underlying.code)"
        }
        return name
    }
}
