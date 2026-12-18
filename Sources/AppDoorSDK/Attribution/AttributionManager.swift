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
    func getDeferredAppleShare() -> DeferredAppleShare?
    func setDeferredAppleShare(_ share: DeferredAppleShare?)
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

/// The parts of Apple's share a launch couldn't read and still owes the server
struct DeferredAppleShare: OptionSet, Equatable {
    let rawValue: Int

    /// `AAAttribution.attributionToken()` — only an `unknown` install can still become an Apple Search Ads install
    static let adServicesToken = DeferredAppleShare(rawValue: 1 << 0)
    /// `AppTransaction.environment` — a test build's install leaves Apple Search Ads once the server knows it
    static let appStoreEnvironment = DeferredAppleShare(rawValue: 1 << 1)

    static let all: DeferredAppleShare = [.adServicesToken, .appStoreEnvironment]
}

/// Manages install attribution and deferred deep linking
@available(iOS 13.0, macOS 10.15, *)
final class AttributionManager {
    // MARK: - Properties

    private let networkManager: NetworkManagerProtocol
    private let storageManager: StorageManagerProtocol
    private let fingerprintCollector: FingerprintCollectorProtocol
    private let adServicesTokenProvider: (_ timeout: TimeInterval) async -> String?
    private let appStoreEnvironmentProvider: (_ timeout: TimeInterval) async -> AppStoreEnvironmentRead
    private let clipboardProvider: () async -> ClipboardRead?
    private let deferredAppleAdsSettleDelay: TimeInterval

    /// Launches (the first one included) on which the SDK tries to deliver Apple's
    /// share it couldn't read within 2 seconds on first launch, before giving up.
    /// StoreKit is asked for the environment once per launch, so a device where it
    /// keeps failing for a while gets this many tries spread over its launches.
    static let deferredAppleAdsTokenAttempts = 10

    /// How long a deferred delivery waits for the AdServices token and for the
    /// launch's App Store environment read — nothing waits on it
    static let deferredReadTimeout: TimeInterval = 10

    // MARK: - Initialization

    /// Creates an attribution manager
    /// - Parameters:
    ///   - networkManager: Network manager for API requests
    ///   - storageManager: Storage manager for caching data
    ///   - fingerprintCollector: Fingerprint collector for device data
    ///   - adServicesTokenProvider: Reads Apple's AdServices token within a timeout (injected in tests)
    ///   - appStoreEnvironmentProvider: Reads the App Store environment of this build within a timeout, or says
    ///     why it can't (injected in tests)
    ///   - clipboardProvider: Reads the clipboard hand-off token and how the read went (injected in tests)
    ///   - deferredAppleAdsSettleDelay: How long to wait before fetching the source again when the
    ///     server is still asking Apple about a deferred token (it asks 3 more times, 5 seconds apart)
    init(
        networkManager: NetworkManagerProtocol,
        storageManager: StorageManagerProtocol,
        fingerprintCollector: FingerprintCollectorProtocol,
        adServicesTokenProvider: @escaping (_ timeout: TimeInterval) async -> String? = { await AdServicesToken.read(timeout: $0) },
        appStoreEnvironmentProvider: @escaping (_ timeout: TimeInterval) async -> AppStoreEnvironmentRead = {
            await AppStoreEnvironment.read(timeout: $0)
        },
        clipboardProvider: @escaping () async -> ClipboardRead? = { await ClipboardToken.read() },
        deferredAppleAdsSettleDelay: TimeInterval = 30
    ) {
        self.networkManager = networkManager
        self.storageManager = storageManager
        self.fingerprintCollector = fingerprintCollector
        self.adServicesTokenProvider = adServicesTokenProvider
        self.appStoreEnvironmentProvider = appStoreEnvironmentProvider
        self.clipboardProvider = clipboardProvider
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
        async let appStoreEnvironment = appStoreEnvironmentProvider(2)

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
        // The read waits for the user's answer to the paste prompt off the main thread.
        // How it went rides along, so the server can count the prompts organic installs see.
        if let clipboard = await clipboardProvider() {
            fingerprint.clipboardResult = clipboard.result.rawValue
            if let referrerClickId = clipboard.clickId {
                fingerprint.referrerClickId = referrerClickId
                AppDoorLogger.log("Deferred clipboard click id found: \(referrerClickId)")
            }
        }

        fingerprint.adServicesToken = await adServicesToken
        let environmentRead = await appStoreEnvironment
        fingerprint.appStoreEnvironment = environmentRead.environment
        fingerprint.appStoreEnvironmentError = environmentRead.environment == nil ? environmentRead.failure : nil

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
        // slow AdServices / StoreKit): owe that part — sendDeferredAppleAdsToken()
        // delivers it after this report and on later launches, each part on its own,
        // so the install neither loses its Apple attribution nor stays counted as an
        // ad install when it's a test build.
        var owed: DeferredAppleShare = []
        if fingerprint.adServicesToken == nil { owed.insert(.adServicesToken) }
        if fingerprint.appStoreEnvironment == nil { owed.insert(.appStoreEnvironment) }
        if !owed.isEmpty {
            storageManager.setDeferredAppleShare(owed)
            storageManager.setDeferredAppleAdsTokenAttempts(0)
        }

        // Mark that app has launched
        storageManager.setHasLaunched()

        return response
    }

    // MARK: - Deferred Apple Ads token

    /// Delivers Apple's share the first launch couldn't read within 2 seconds — the
    /// AdServices token and the App Store environment, each on its own. Called in the
    /// background after every install report (first launch and later ones); does
    /// nothing unless something is owed.
    ///
    /// An owed token is read fresh each time (it's valid for 24 hours from the read)
    /// and posted to `…/apple-ads-token` — with the environment when this launch has
    /// it, so the server classifies with both at once. The server turns an `unknown`
    /// install into `apple_search_ads` but never overrides a source already decided by
    /// a link click or a referrer. When it says Apple had no answer yet (`retry`), the
    /// source is fetched again after the server's own retries.
    ///
    /// An owed environment the token request didn't settle (no token owed or read, the
    /// request failed, or its answer didn't confirm the environment) goes to
    /// `…/app-store-environment` — with the reason when this launch couldn't read it
    /// either (diagnostics). A late `Sandbox`/`Xcode` takes a test build's install out
    /// of `apple_search_ads`.
    ///
    /// Each part is settled once the server has it: the token when the server
    /// answered without `retry` (or the install left `unknown` after it), the
    /// environment when the server answers with one. A part the server refuses with a
    /// 4xx other than 408/429 (an older server without the endpoint) is dropped.
    /// Everything else — unreadable, offline, 5xx — stays owed for the next launch, up
    /// to `deferredAppleAdsTokenAttempts` launches.
    /// - Returns: The install source the server last answered with (also cached), or nil
    @discardableResult
    func sendDeferredAppleAdsToken() async -> InstallSource? {
        guard let attempts = storageManager.getDeferredAppleAdsTokenAttempts() else {
            return nil
        }
        guard attempts < Self.deferredAppleAdsTokenAttempts,
              let installId = storageManager.getInstallId(), !installId.isEmpty else {
            settle([])
            return nil
        }
        storageManager.setDeferredAppleAdsTokenAttempts(attempts + 1)
        // SDK 2.2.0 owed both parts without recording which
        var owed = storageManager.getDeferredAppleShare() ?? .all
        let owesToken = owed.contains(.adServicesToken)
        let owesEnvironment = owed.contains(.appStoreEnvironment)

        async let tokenRead = owesToken ? adServicesTokenProvider(Self.deferredReadTimeout) : nil
        async let environmentRead = owesEnvironment ? appStoreEnvironmentProvider(Self.deferredReadTimeout) : nil
        let token = await tokenRead
        let environment = await environmentRead
        var installSource: InstallSource?

        if owesToken {
            if let token = token {
                switch await postDeferredToken(installId: installId, token: token, environment: environment?.environment) {
                case .answered(let source, let tokenSettled):
                    installSource = source ?? installSource
                    if tokenSettled { owed.remove(.adServicesToken) }
                    if source?.appStoreEnvironment != nil { owed.remove(.appStoreEnvironment) }
                case .refused:
                    owed.remove(.adServicesToken)
                case .failed:
                    break
                }
            } else {
                AppDoorLogger.log("AdServices token still unavailable (attempt \(attempts + 1))")
            }
        }

        // The environment — or why this launch couldn't read it either — unless the server confirmed it
        // with the token: it rode on a token request that failed, or the answer couldn't say
        if owed.contains(.appStoreEnvironment), let environment = environment {
            switch await postDeferredEnvironment(installId: installId, read: environment) {
            case .answered(let source, let known):
                installSource = source ?? installSource
                if known { owed.remove(.appStoreEnvironment) }
            case .refused:
                owed.remove(.appStoreEnvironment)
            case .failed:
                break
            }
        }

        settle(owed)
        return installSource
    }

    /// Records what's still owed — clearing the debt once nothing is
    private func settle(_ owed: DeferredAppleShare) {
        if owed.isEmpty {
            storageManager.setDeferredAppleAdsTokenAttempts(nil)
            storageManager.setDeferredAppleShare(nil)
        } else {
            storageManager.setDeferredAppleShare(owed)
        }
    }

    private enum DeferredDelivery<Settled> {
        /// The server took it: the source it answered with, and whether that part is settled
        case answered(InstallSource?, Settled)
        /// The server refused it for good (an older server without the endpoint)
        case refused
        /// Offline, timed out, rate-limited or a server error — try again next launch
        case failed
    }

    private func postDeferredToken(installId: String, token: String, environment: String?) async -> DeferredDelivery<Bool> {
        do {
            let response: DeferredAppleAdsTokenResponse = try await networkManager.request(
                endpoint: "/api/sdk/v1/install/\(installId)/apple-ads-token",
                method: .post,
                body: DeferredAppleAdsToken(adServicesToken: token, appStoreEnvironment: environment),
                headers: nil
            )
            if let installSource = response.installSource {
                storageManager.saveInstallSource(installSource)
            }
            guard response.retry else {
                return .answered(response.installSource, true)
            }
            // Apple had no record yet: the server keeps asking for ~15 seconds after
            // answering and settles the install itself. Pick that up in this session;
            // if it's still unknown, the token stays owed for the next launch.
            try? await Task.sleep(nanoseconds: UInt64(deferredAppleAdsSettleDelay * 1_000_000_000))
            if let settled = try? await refreshInstallSource(), settled.source != InstallSource.unknown {
                return .answered(settled, true)
            }
            return .answered(response.installSource, false)
        } catch {
            return deliveryFailure(error, what: "deferred AdServices token")
        }
    }

    private func postDeferredEnvironment(installId: String, read: AppStoreEnvironmentRead) async -> DeferredDelivery<Bool> {
        do {
            let response: DeferredAppStoreEnvironmentResponse = try await networkManager.request(
                endpoint: "/api/sdk/v1/install/\(installId)/app-store-environment",
                method: .post,
                body: DeferredAppStoreEnvironment(read),
                headers: nil
            )
            if let installSource = response.installSource {
                storageManager.saveInstallSource(installSource)
            }
            return .answered(response.installSource, response.appStoreEnvironment != nil)
        } catch {
            return deliveryFailure(error, what: "deferred App Store environment")
        }
    }

    private func deliveryFailure<Settled>(_ error: Error, what: String) -> DeferredDelivery<Settled> {
        if case let AppDoorError.invalidResponse(statusCode?, _) = error,
           (400..<500).contains(statusCode), statusCode != 408, statusCode != 429 {
            AppDoorLogger.log("Server refused the \(what) (\(statusCode)) — not sending it again")
            return .refused
        }
        AppDoorLogger.log("The \(what) wasn't delivered, trying next launch: \(error)")
        return .failed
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
