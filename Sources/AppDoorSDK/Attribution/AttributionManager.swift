//
//  AttributionManager.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation

// MARK: - Protocols for Dependency Injection

protocol NetworkManagerProtocol {
    func request<T: Decodable>(
        endpoint: String,
        method: HTTPMethod,
        body: Encodable?,
        headers: [String: String]?
    ) async throws -> T
}

protocol StorageManagerProtocol {
    func saveInstallId(_ installId: String)
    func saveInstallData(_ data: DeepLinkData)
    func setHasLaunched()
    func getInstallId() -> String?
    func getInstallData() -> DeepLinkData?
    func saveInstallSource(_ source: InstallSource)
    func getInstallSource() -> InstallSource?
    func getDeferredAppleAdsTokenAttempts() -> Int?
    func setDeferredAppleAdsTokenAttempts(_ attempts: Int?)
    func isFirstLaunch() -> Bool
    func clearAll()
}

protocol FingerprintCollectorProtocol {
    func collectFingerprint(
        attributionWindowHours: Int,
        deviceId: String?,
        appToken: String?
    ) -> DeviceFingerprint
}

// MARK: - Protocol Conformance

@available(iOS 13.0, macOS 10.15, *)
extension NetworkManager: NetworkManagerProtocol {}

extension StorageManager: StorageManagerProtocol {}

extension FingerprintCollector: FingerprintCollectorProtocol {}

/// Manages install attribution and deferred deep linking
@available(iOS 13.0, macOS 10.15, *)
final class AttributionManager {
    // MARK: - Properties

    private let networkManager: NetworkManagerProtocol
    private let storageManager: StorageManagerProtocol
    private let fingerprintCollector: FingerprintCollectorProtocol
    private let adServicesTokenProvider: (_ timeout: TimeInterval) async -> String?
    private let appStoreEnvironmentProvider: () async -> String?
    private let deferredAppleAdsSettleDelay: TimeInterval

    /// Launches (the first one included) on which the SDK tries to deliver an
    /// AdServices token it couldn't read within 2 seconds on first launch, before giving up
    static let deferredAppleAdsTokenAttempts = 5

    // MARK: - Initialization

    /// Creates an attribution manager
    /// - Parameters:
    ///   - networkManager: Network manager for API requests
    ///   - storageManager: Storage manager for caching data
    ///   - fingerprintCollector: Fingerprint collector for device data
    ///   - adServicesTokenProvider: Reads Apple's AdServices token within a timeout (injected in tests)
    ///   - appStoreEnvironmentProvider: Reads the App Store environment of this build (injected in tests)
    ///   - deferredAppleAdsSettleDelay: How long to wait before fetching the source again when the
    ///     server is still asking Apple about a deferred token (it asks 3 more times, 5 seconds apart)
    init(
        networkManager: NetworkManagerProtocol,
        storageManager: StorageManagerProtocol,
        fingerprintCollector: FingerprintCollectorProtocol,
        adServicesTokenProvider: @escaping (_ timeout: TimeInterval) async -> String? = { await AdServicesToken.read(timeout: $0) },
        appStoreEnvironmentProvider: @escaping () async -> String? = { await AppStoreEnvironment.read() },
        deferredAppleAdsSettleDelay: TimeInterval = 30
    ) {
        self.networkManager = networkManager
        self.storageManager = storageManager
        self.fingerprintCollector = fingerprintCollector
        self.adServicesTokenProvider = adServicesTokenProvider
        self.appStoreEnvironmentProvider = appStoreEnvironmentProvider
        self.deferredAppleAdsSettleDelay = deferredAppleAdsSettleDelay
    }

    // MARK: - Install Attribution

    /// Reports an install to the backend and retrieves attribution data
    ///
    /// - Parameters:
    ///   - attributionWindowHours: Attribution window in hours
    ///   - deviceId: Optional device ID (IDFA/IDFV) if user consented
    ///   - appToken: Optional public workspace token (Cloud organic-install scoping)
    /// - Returns: Install response with attribution data
    /// - Throws: AppDoorError on failure
    func reportInstall(
        attributionWindowHours: Int,
        deviceId: String? = nil,
        appToken: String? = nil
    ) async throws -> InstallResponse {
        // Idempotency: report an install at most once per device install. The SDK is
        // re-created on every process start and the deferred hand-off token (iOS
        // clipboard) resolves to the same click, so without this gate every app
        // launch would POST a duplicate install_event attributed to the same click —
        // inflating install counts many-fold. Mirrors the Expo SDK.
        if !storageManager.isFirstLaunch() {
            AppDoorLogger.log("Not first launch — returning cached install attribution")
            return buildCachedResponse()
        }

        // Apple Search Ads: the server exchanges this token with Apple's
        // attribution API. Absent on the Simulator — the install stays unknown.
        // The App Store environment tells the server whether this is a test build
        // (TestFlight, development) whose Apple answer is a test payload. Both start
        // now, alongside the clipboard read, and neither holds the report past 2 seconds.
        async let adServicesToken = adServicesTokenProvider(2)
        async let appStoreEnvironment = appStoreEnvironmentProvider()

        // Collect device fingerprint
        var fingerprint = fingerprintCollector.collectFingerprint(
            attributionWindowHours: attributionWindowHours,
            deviceId: deviceId,
            appToken: appToken
        )

        // Deterministic deferred-link token (Apple-compliant). Apple prohibits
        // fingerprinting on iOS, so the server never fingerprint-matches iOS
        // installs — the clipboard hand-off token is how an iOS install attributes
        // to a click. When present, the backend resolves it to an exact match.
        if let referrerClickId = await ClipboardToken.readClickId() {
            fingerprint.referrerClickId = referrerClickId
            AppDoorLogger.log("Deferred clipboard click id found: \(referrerClickId)")
        }

        fingerprint.adServicesToken = await adServicesToken
        fingerprint.appStoreEnvironment = await appStoreEnvironment

        AppDoorLogger.log("Reporting install with fingerprint: \(fingerprint)")

        // Send install request to backend
        let response: InstallResponse = try await networkManager.request(
            endpoint: "/api/sdk/v1/install",
            method: .post,
            body: fingerprint,
            headers: nil
        )

        AppDoorLogger.log("Install response: \(response)")

        // Cache install ID
        storageManager.saveInstallId(response.installId)

        // Cache install source (where this install came from)
        if let installSource = response.installSource {
            storageManager.saveInstallSource(installSource)
        }

        // Cache deep link data if attributed
        if let deepLinkData = response.deepLinkData {
            storageManager.saveInstallData(deepLinkData)
            AppDoorLogger.log("Install attributed with confidence: \(response.confidenceScore)%")
        } else {
            AppDoorLogger.log("Organic install (no attribution)")
        }

        // The token or the environment couldn't be read in time (offline first launch,
        // slow AdServices / StoreKit): owe Apple's share — sendDeferredAppleAdsToken()
        // delivers a fresh token and the environment after this report and on later
        // launches, so the install neither loses its Apple attribution nor stays
        // counted as an ad install when it's a test build.
        if fingerprint.adServicesToken == nil || fingerprint.appStoreEnvironment == nil {
            storageManager.setDeferredAppleAdsTokenAttempts(0)
        }

        // Mark that app has launched
        storageManager.setHasLaunched()

        return response
    }

    // MARK: - Deferred Apple Ads token

    /// Delivers Apple's share the first launch couldn't read within 2 seconds — the
    /// AdServices token and the App Store environment. Called in the background
    /// after every install report (first launch and later ones); does nothing
    /// unless something is owed.
    ///
    /// Apple's token is read fresh each time (it's valid for 24 hours from the
    /// read) and posted to the server, which turns an `unknown` install into
    /// `apple_search_ads` but never overrides a source already decided by a link
    /// click or a referrer; a late `Sandbox`/`Xcode` environment takes a test
    /// build's install out of `apple_search_ads`. When the server says Apple had no
    /// answer yet (`retry`), the source is fetched again after the server's own
    /// retries. The debt is kept when the token still can't be read, the network
    /// fails, the install is still unknown after `retry`, or the server still
    /// doesn't know the environment; it's dropped once the server settles it, on a
    /// 4xx other than 408/429 (an older server without this endpoint), or after
    /// `deferredAppleAdsTokenAttempts` launches.
    /// - Returns: The install source the server answered with (also cached), or nil
    @discardableResult
    func sendDeferredAppleAdsToken() async -> InstallSource? {
        guard let attempts = storageManager.getDeferredAppleAdsTokenAttempts() else {
            return nil
        }
        guard attempts < Self.deferredAppleAdsTokenAttempts,
              let installId = storageManager.getInstallId(), !installId.isEmpty else {
            storageManager.setDeferredAppleAdsTokenAttempts(nil)
            return nil
        }
        storageManager.setDeferredAppleAdsTokenAttempts(attempts + 1)

        // Nothing waits on this read, so it gets longer than the first launch's 2 seconds
        async let token = adServicesTokenProvider(10)
        async let appStoreEnvironment = appStoreEnvironmentProvider()
        guard let token = await token else {
            AppDoorLogger.log("AdServices token still unavailable (attempt \(attempts + 1))")
            return nil
        }
        let environment = await appStoreEnvironment
        let body = DeferredAppleAdsToken(adServicesToken: token, appStoreEnvironment: environment)
        // Settled only once the server knows the environment too (sent now, or at install)
        let environmentKnown = { (source: InstallSource?) in environment != nil || source?.appStoreEnvironment != nil }

        do {
            let response: DeferredAppleAdsTokenResponse = try await networkManager.request(
                endpoint: "/api/sdk/v1/install/\(installId)/apple-ads-token",
                method: .post,
                body: body,
                headers: nil
            )
            if let installSource = response.installSource {
                storageManager.saveInstallSource(installSource)
            }
            guard response.retry else {
                if environmentKnown(response.installSource) {
                    storageManager.setDeferredAppleAdsTokenAttempts(nil)
                }
                return response.installSource
            }
            // Apple had no record yet: the server keeps asking for ~15 seconds after
            // answering and settles the install itself. Pick that up in this session;
            // if it's still unknown, the debt stays for the next launch.
            try? await Task.sleep(nanoseconds: UInt64(deferredAppleAdsSettleDelay * 1_000_000_000))
            if let settled = try? await refreshInstallSource(), settled.source != InstallSource.unknown {
                if environmentKnown(settled) {
                    storageManager.setDeferredAppleAdsTokenAttempts(nil)
                }
                return settled
            }
            return response.installSource
        } catch let AppDoorError.invalidResponse(statusCode?, _)
            where (400..<500).contains(statusCode) && statusCode != 408 && statusCode != 429 {
            AppDoorLogger.log("Server refused the deferred AdServices token (\(statusCode)) — not sending it again")
            storageManager.setDeferredAppleAdsTokenAttempts(nil)
            return nil
        } catch {
            AppDoorLogger.log("Deferred AdServices token not delivered, trying next launch: \(error)")
            return nil
        }
    }

    /// Builds an install response from cached attribution without hitting the
    /// network — returned on every launch after the first so repeat launches don't
    /// create duplicate install events.
    private func buildCachedResponse() -> InstallResponse {
        let deepLinkData = storageManager.getInstallData()
        return InstallResponse(
            installId: storageManager.getInstallId() ?? "",
            attributed: deepLinkData != nil,
            confidenceScore: deepLinkData != nil ? 100 : 0,
            matchedFactors: [],
            deepLinkData: deepLinkData,
            installSource: storageManager.getInstallSource()
        )
    }

    // MARK: - Install Source

    /// Fetches this install's source from the server again and caches it — for
    /// a source that was still `pending` at install time (Apple's record wasn't
    /// ready), or an install reported by an older SDK.
    /// - Returns: The install source, or nil when there is no install id yet
    /// - Throws: AppDoorError on network failure
    func refreshInstallSource() async throws -> InstallSource? {
        guard let installId = storageManager.getInstallId(), !installId.isEmpty else {
            return nil
        }
        let response: InstallSourceResponse = try await networkManager.request(
            endpoint: "/api/sdk/v1/install/\(installId)/source",
            method: .get,
            body: nil,
            headers: nil
        )
        if let installSource = response.installSource {
            storageManager.saveInstallSource(installSource)
        }
        return response.installSource
    }

    /// Retrieves the cached install source
    func getInstallSource() -> InstallSource? {
        storageManager.getInstallSource()
    }

    // MARK: - Data Retrieval

    /// Retrieves the install ID
    /// - Returns: Install ID if available, nil otherwise
    func getInstallId() -> String? {
        storageManager.getInstallId()
    }

    /// Retrieves the cached install attribution data
    /// - Returns: Deep link data if available, nil otherwise
    func getInstallData() -> DeepLinkData? {
        storageManager.getInstallData()
    }

    /// Checks if this is the first launch
    /// - Returns: True if first launch, false otherwise
    func isFirstLaunch() -> Bool {
        storageManager.isFirstLaunch()
    }

    // MARK: - Data Management

    /// Clears all cached attribution data
    func clearData() {
        storageManager.clearAll()
        AppDoorLogger.log("Attribution data cleared")
    }
}
