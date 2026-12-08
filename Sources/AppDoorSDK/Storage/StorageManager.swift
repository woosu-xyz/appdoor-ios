//
//  StorageManager.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation

/// Protocol for UserDefaults to enable mocking in tests
protocol UserDefaultsProtocol {
    func set(_ value: Any?, forKey key: String)
    func string(forKey key: String) -> String?
    func data(forKey key: String) -> Data?
    func bool(forKey key: String) -> Bool
    func object(forKey key: String) -> Any?
    func removeObject(forKey key: String)
}

extension UserDefaults: UserDefaultsProtocol {}

/// Manages persistent storage for the SDK using UserDefaults
final class StorageManager {
    // MARK: - Properties

    private let userDefaults: UserDefaultsProtocol
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    /// Serial queue for thread-safe storage operations
    private let queue = DispatchQueue(label: "app.appdoor.sdk.storage", qos: .utility)

    // MARK: - Initialization

    /// Creates a storage manager with the specified UserDefaults
    /// - Parameter userDefaults: The UserDefaults instance to use (defaults to .standard)
    init(userDefaults: UserDefaultsProtocol = UserDefaults.standard) {
        self.userDefaults = userDefaults
    }

    // MARK: - Install ID

    /// Saves the install ID
    /// - Parameter installId: The install ID to save
    func saveInstallId(_ installId: String) {
        queue.async { [weak self] in
            self?.userDefaults.set(installId, forKey: StorageKeys.installId)
        }
    }

    /// Retrieves the saved install ID
    /// - Returns: The install ID if it exists, nil otherwise
    func getInstallId() -> String? {
        queue.sync {
            userDefaults.string(forKey: StorageKeys.installId)
        }
    }

    // MARK: - Install Data

    /// Saves the deep link data from attribution
    /// - Parameter data: The deep link data to save
    func saveInstallData(_ data: DeepLinkData) {
        queue.async { [weak self] in
            guard let self = self else { return }

            do {
                let encoded = try self.encoder.encode(data)
                self.userDefaults.set(encoded, forKey: StorageKeys.installData)
            } catch {
                AppDoorLogger.log("Failed to encode install data: \(error)")
            }
        }
    }

    /// Retrieves the saved deep link data
    /// - Returns: The deep link data if it exists and can be decoded, nil otherwise
    func getInstallData() -> DeepLinkData? {
        queue.sync {
            guard let data = userDefaults.data(forKey: StorageKeys.installData) else {
                return nil
            }

            do {
                return try decoder.decode(DeepLinkData.self, from: data)
            } catch {
                AppDoorLogger.log("Failed to decode install data: \(error)")
                return nil
            }
        }
    }

    // MARK: - Install Source

    /// Saves the install source the server classified
    func saveInstallSource(_ source: InstallSource) {
        queue.async { [weak self] in
            guard let self = self else { return }

            do {
                let encoded = try self.encoder.encode(source)
                self.userDefaults.set(encoded, forKey: StorageKeys.installSource)
            } catch {
                AppDoorLogger.log("Failed to encode install source: \(error)")
            }
        }
    }

    /// Retrieves the saved install source
    func getInstallSource() -> InstallSource? {
        queue.sync {
            guard let data = userDefaults.data(forKey: StorageKeys.installSource) else {
                return nil
            }

            do {
                return try decoder.decode(InstallSource.self, from: data)
            } catch {
                AppDoorLogger.log("Failed to decode install source: \(error)")
                return nil
            }
        }
    }

    // MARK: - First Launch

    /// Checks if this is the first launch of the app
    /// - Returns: True if this is the first launch, false otherwise
    func isFirstLaunch() -> Bool {
        queue.sync {
            // If the key doesn't exist, it defaults to false, so we invert the logic
            // We store "hasLaunched" and check if it's false
            let hasLaunched = userDefaults.bool(forKey: StorageKeys.firstLaunch)
            return !hasLaunched
        }
    }

    /// Marks that the app has launched (no longer first launch)
    func setHasLaunched() {
        queue.async { [weak self] in
            self?.userDefaults.set(true, forKey: StorageKeys.firstLaunch)
        }
    }

    // MARK: - Deferred Apple Ads token

    /// Launches spent delivering Apple's share the first launch couldn't read (the
    /// AdServices token and/or the App Store environment), or nil when nothing is owed
    func getDeferredAppleAdsTokenAttempts() -> Int? {
        queue.sync {
            userDefaults.object(forKey: StorageKeys.deferredAppleAdsTokenAttempts) as? Int
        }
    }

    /// Owes Apple's share (0 attempts so far), counts an attempt, or — with nil — clears it
    func setDeferredAppleAdsTokenAttempts(_ attempts: Int?) {
        queue.async { [weak self] in
            if let attempts = attempts {
                self?.userDefaults.set(attempts, forKey: StorageKeys.deferredAppleAdsTokenAttempts)
            } else {
                self?.userDefaults.removeObject(forKey: StorageKeys.deferredAppleAdsTokenAttempts)
            }
        }
    }

    /// Which parts of Apple's share are still owed, or nil when not recorded
    /// (nothing owed, or a debt written by SDK 2.2.0)
    func getDeferredAppleShare() -> DeferredAppleShare? {
        queue.sync {
            (userDefaults.object(forKey: StorageKeys.deferredAppleShare) as? Int).map(DeferredAppleShare.init(rawValue:))
        }
    }

    /// Records which parts are owed, or — with nil — clears it
    func setDeferredAppleShare(_ share: DeferredAppleShare?) {
        queue.async { [weak self] in
            if let share = share {
                self?.userDefaults.set(share.rawValue, forKey: StorageKeys.deferredAppleShare)
            } else {
                self?.userDefaults.removeObject(forKey: StorageKeys.deferredAppleShare)
            }
        }
    }

    // MARK: - Clear Data

    /// Clears all stored SDK data
    /// - Note: This removes install ID, install data, install source, first launch flag,
    ///   and any owed AdServices token or App Store environment
    func clearAll() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.userDefaults.removeObject(forKey: StorageKeys.installId)
            self.userDefaults.removeObject(forKey: StorageKeys.installData)
            self.userDefaults.removeObject(forKey: StorageKeys.installSource)
            self.userDefaults.removeObject(forKey: StorageKeys.firstLaunch)
            self.userDefaults.removeObject(forKey: StorageKeys.deferredAppleAdsTokenAttempts)
            self.userDefaults.removeObject(forKey: StorageKeys.deferredAppleShare)
        }
    }
}

// MARK: - Logger Helper

/// Simple logger for debug mode
struct AppDoorLogger {
    static var isDebugEnabled = false

    static func log(_ message: String) {
        if isDebugEnabled {
            // swiftlint:disable:next no_print
            print("[AppDoor] \(message)")
        }
    }
}
