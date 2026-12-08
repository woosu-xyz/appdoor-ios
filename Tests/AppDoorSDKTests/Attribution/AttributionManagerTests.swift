//
//  AttributionManagerTests.swift
//  AppDoorSDKTests
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

@testable import AppDoorSDK
import XCTest

@available(iOS 13.0, macOS 10.15, *)
final class AttributionManagerTests: XCTestCase {
    var sut: AttributionManager!
    var mockNetworkManager: MockNetworkManager!
    var mockStorageManager: MockStorageManager!
    var mockFingerprintCollector: MockFingerprintCollector!

    override func setUp() {
        super.setUp()
        mockNetworkManager = MockNetworkManager()
        mockStorageManager = MockStorageManager()
        mockFingerprintCollector = MockFingerprintCollector()

        sut = AttributionManager(
            networkManager: mockNetworkManager,
            storageManager: mockStorageManager,
            fingerprintCollector: mockFingerprintCollector,
            adServicesTokenProvider: { _ in nil },
            appStoreEnvironmentProvider: { nil }
        )
    }

    override func tearDown() {
        sut = nil
        mockNetworkManager = nil
        mockStorageManager = nil
        mockFingerprintCollector = nil
        super.tearDown()
    }

    // MARK: - Install Attribution Tests

    func testReportInstallAttributedResponse() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "test-install-id-123",
            attributed: true,
            confidenceScore: 85.0,
            matchedFactors: ["userAgent", "timezone", "screenResolution"],
            deepLinkData: DeepLinkData(
                shortCode: "abc123",
                iosURL: "myapp://product/456",
                utmParameters: UTMParameters(source: "facebook", campaign: "summer")
            )
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        let response = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertEqual(response.installId, "test-install-id-123")
        XCTAssertTrue(response.attributed)
        XCTAssertEqual(response.confidenceScore, 85.0)
        XCTAssertEqual(response.matchedFactors.count, 3)
        XCTAssertNotNil(response.deepLinkData)
        XCTAssertEqual(response.deepLinkData?.shortCode, "abc123")
    }

    func testReportInstallOrganicResponse() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "organic-install-id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        let response = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertEqual(response.installId, "organic-install-id")
        XCTAssertFalse(response.attributed)
        XCTAssertEqual(response.confidenceScore, 0)
        XCTAssertTrue(response.matchedFactors.isEmpty)
        XCTAssertNil(response.deepLinkData)
    }

    func testReportInstallCachesInstallId() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "cached-id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        _ = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertEqual(mockStorageManager.savedInstallId, "cached-id")
    }

    func testReportInstallCachesDeepLinkDataWhenAttributed() async throws {
        // Arrange
        let deepLinkData = DeepLinkData(
            shortCode: "test123",
            iosURL: "myapp://test"
        )

        let expectedResponse = InstallResponse(
            installId: "test-id",
            attributed: true,
            confidenceScore: 90,
            matchedFactors: ["userAgent"],
            deepLinkData: deepLinkData
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        _ = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertNotNil(mockStorageManager.savedInstallData)
        XCTAssertEqual(mockStorageManager.savedInstallData?.shortCode, "test123")
    }

    func testReportInstallDoesNotCacheDeepLinkDataWhenOrganic() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "organic-id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        _ = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertNil(mockStorageManager.savedInstallData)
    }

    func testReportInstallMarksHasLaunched() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "test-id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        _ = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertTrue(mockStorageManager.hasLaunchedCalled)
    }

    func testReportInstallCollectsFingerprint() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "test-id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        _ = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertTrue(mockFingerprintCollector.collectCalled)
        XCTAssertEqual(mockFingerprintCollector.lastAttributionWindow, 168)
    }

    func testReportInstallWithDeviceId() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "test-id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        _ = try await sut.reportInstall(
            attributionWindowHours: 168,
            deviceId: "test-device-id"
        )

        // Assert
        XCTAssertEqual(mockFingerprintCollector.lastDeviceId, "test-device-id")
    }

    func testReportInstallSendsCorrectEndpoint() async throws {
        // Arrange
        let expectedResponse = InstallResponse(
            installId: "test-id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = expectedResponse

        // Act
        _ = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertEqual(mockNetworkManager.lastEndpoint, "/api/sdk/v1/install")
        XCTAssertEqual(mockNetworkManager.lastMethod, .post)
    }

    // MARK: - Network Error Tests

    func testReportInstallNetworkError() async {
        // Arrange
        mockNetworkManager.mockError = AppDoorError.networkError(
            NSError(domain: "test", code: -1)
        )

        // Act & Assert
        do {
            _ = try await sut.reportInstall(attributionWindowHours: 168)
            XCTFail("Should throw error")
        } catch {
            // Expected
            XCTAssertNotNil(error)
        }
    }

    func testReportInstallInvalidResponse() async {
        // Arrange
        mockNetworkManager.mockError = AppDoorError.invalidResponse(
            statusCode: 500,
            message: "Server error"
        )

        // Act & Assert
        do {
            _ = try await sut.reportInstall(attributionWindowHours: 168)
            XCTFail("Should throw error")
        } catch let error as AppDoorError {
            if case .invalidResponse(let statusCode, _) = error {
                XCTAssertEqual(statusCode, 500)
            } else {
                XCTFail("Wrong error type")
            }
        } catch {
            XCTFail("Unexpected error type")
        }
    }

    // MARK: - Data Retrieval Tests

    func testGetInstallIdReturnsStoredValue() {
        // Arrange
        mockStorageManager.mockInstallId = "stored-id"

        // Act
        let installId = sut.getInstallId()

        // Assert
        XCTAssertEqual(installId, "stored-id")
    }

    func testGetInstallIdReturnsNilWhenNotStored() {
        // Arrange
        mockStorageManager.mockInstallId = nil

        // Act
        let installId = sut.getInstallId()

        // Assert
        XCTAssertNil(installId)
    }

    func testGetInstallDataReturnsStoredValue() {
        // Arrange
        let testData = DeepLinkData(
            shortCode: "abc123",
            iosURL: "myapp://test"
        )
        mockStorageManager.mockInstallData = testData

        // Act
        let data = sut.getInstallData()

        // Assert
        XCTAssertEqual(data?.shortCode, "abc123")
    }

    func testGetInstallDataReturnsNilWhenNotStored() {
        // Arrange
        mockStorageManager.mockInstallData = nil

        // Act
        let data = sut.getInstallData()

        // Assert
        XCTAssertNil(data)
    }

    func testIsFirstLaunchReturnsTrueInitially() {
        // Arrange
        mockStorageManager.mockIsFirstLaunch = true

        // Act
        let isFirst = sut.isFirstLaunch()

        // Assert
        XCTAssertTrue(isFirst)
    }

    func testIsFirstLaunchReturnsFalseAfterLaunch() {
        // Arrange
        mockStorageManager.mockIsFirstLaunch = false

        // Act
        let isFirst = sut.isFirstLaunch()

        // Assert
        XCTAssertFalse(isFirst)
    }

    // MARK: - Clear Data Tests

    func testClearDataCallsStorageClearAll() {
        // Act
        sut.clearData()

        // Assert
        XCTAssertTrue(mockStorageManager.clearAllCalled)
    }

    // MARK: - Attribution Scenarios

    func testHighConfidenceAttribution() async throws {
        // Arrange
        let response = InstallResponse(
            installId: "id",
            attributed: true,
            confidenceScore: 95,
            matchedFactors: ["userAgent", "timezone", "screenResolution", "language"],
            deepLinkData: DeepLinkData(shortCode: "high-conf")
        )

        mockNetworkManager.mockResponse = response

        // Act
        let result = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertTrue(result.attributed)
        XCTAssertGreaterThan(result.confidenceScore, 70)
        XCTAssertNotNil(result.deepLinkData)
    }

    func testLowConfidenceNoAttribution() async throws {
        // Arrange
        let response = InstallResponse(
            installId: "id",
            attributed: false,
            confidenceScore: 45,
            matchedFactors: ["timezone"],
            deepLinkData: nil
        )

        mockNetworkManager.mockResponse = response

        // Act
        let result = try await sut.reportInstall(attributionWindowHours: 168)

        // Assert
        XCTAssertFalse(result.attributed)
        XCTAssertLessThan(result.confidenceScore, 70)
        XCTAssertNil(result.deepLinkData)
    }

    // MARK: - Install Source Tests

    private func organic(installSource: InstallSource? = nil) -> InstallResponse {
        InstallResponse(
            installId: "id",
            attributed: false,
            confidenceScore: 0,
            matchedFactors: [],
            deepLinkData: nil,
            installSource: installSource
        )
    }

    func testReportInstallSendsAdServicesToken() async throws {
        sut = AttributionManager(
            networkManager: mockNetworkManager,
            storageManager: mockStorageManager,
            fingerprintCollector: mockFingerprintCollector,
            adServicesTokenProvider: { _ in "asa-token-123" }
        )
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)

        let body = try XCTUnwrap(mockNetworkManager.lastBody as? DeviceFingerprint)
        XCTAssertEqual(body.adServicesToken, "asa-token-123")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        XCTAssertEqual(json?["adServicesToken"] as? String, "asa-token-123")
    }

    func testReportInstallWithoutTokenOmitsTheField() async throws {
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)

        let body = try XCTUnwrap(mockNetworkManager.lastBody as? DeviceFingerprint)
        XCTAssertNil(body.adServicesToken)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        XCTAssertNil(json?["adServicesToken"])
    }

    func testReportInstallCachesInstallSourceAndServesItLater() async throws {
        let source = InstallSource(
            source: InstallSource.appleSearchAds,
            method: "apple_ads",
            campaignId: "542370539",
            adSetId: "542317095",
            adId: "542317136",
            keywordId: "87675432"
        )
        mockNetworkManager.mockResponse = organic(installSource: source)

        let first = try await sut.reportInstall(attributionWindowHours: 168)
        XCTAssertEqual(first.installSource, source)
        XCTAssertEqual(mockStorageManager.savedInstallSource, source)
        XCTAssertEqual(sut.getInstallSource(), source)

        mockStorageManager.mockIsFirstLaunch = false
        mockStorageManager.mockInstallId = "id"
        let again = try await sut.reportInstall(attributionWindowHours: 168)
        XCTAssertEqual(mockNetworkManager.requestCount, 1)
        XCTAssertEqual(again.installSource, source)
    }

    func testRefreshInstallSourceAsksServerAndCaches() async throws {
        mockStorageManager.mockInstallId = "22222222-2222-4222-8222-222222222222"
        let json = """
        {"installId":"22222222-2222-4222-8222-222222222222",
         "installSource":{"source":"apple_search_ads","method":"apple_ads","pending":false,"campaignId":"542370539"}}
        """.data(using: .utf8)!
        mockNetworkManager.mockResponse = try JSONDecoder().decode(InstallSourceResponse.self, from: json)

        let refreshed = try await sut.refreshInstallSource()

        XCTAssertEqual(refreshed?.source, "apple_search_ads")
        XCTAssertEqual(refreshed?.campaignId, "542370539")
        XCTAssertEqual(mockNetworkManager.lastEndpoint, "/api/sdk/v1/install/22222222-2222-4222-8222-222222222222/source")
        XCTAssertEqual(mockNetworkManager.lastMethod, .get)
        XCTAssertEqual(mockStorageManager.savedInstallSource, refreshed)
    }

    func testRefreshInstallSourceWithoutInstallIdDoesNothing() async throws {
        let refreshed = try await sut.refreshInstallSource()
        XCTAssertNil(refreshed)
        XCTAssertEqual(mockNetworkManager.requestCount, 0)
    }
    // MARK: - App Store environment & deferred Apple Ads token

    private func manager(
        token: @escaping (TimeInterval) async -> String?,
        environment: String? = nil
    ) -> AttributionManager {
        AttributionManager(
            networkManager: mockNetworkManager,
            storageManager: mockStorageManager,
            fingerprintCollector: mockFingerprintCollector,
            adServicesTokenProvider: token,
            appStoreEnvironmentProvider: { environment },
            deferredAppleAdsSettleDelay: 0
        )
    }

    private func lateResponse(retry: Bool, source: String = InstallSource.appleSearchAds) throws -> DeferredAppleAdsTokenResponse {
        let json = """
        {"installId":"22222222-2222-4222-8222-222222222222","retry":\(retry),
         "installSource":{"source":"\(source)","method":"apple_ads","pending":false,"campaignId":"542370539",
           "conversionType":"Download","claimType":"Click","countryOrRegion":"KR","appStoreEnvironment":"Production"}}
        """.data(using: .utf8)!
        return try JSONDecoder().decode(DeferredAppleAdsTokenResponse.self, from: json)
    }

    func testReportInstallSendsTheAppStoreEnvironment() async throws {
        sut = manager(token: { _ in "asa-token" }, environment: "Sandbox")
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)

        let body = try XCTUnwrap(mockNetworkManager.lastBody as? DeviceFingerprint)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        XCTAssertEqual(json?["appStoreEnvironment"] as? String, "Sandbox")
        XCTAssertEqual(json?["adServicesToken"] as? String, "asa-token")
    }

    func testReportInstallOmitsAnUnreadableEnvironment() async throws {
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)

        let body = try XCTUnwrap(mockNetworkManager.lastBody as? DeviceFingerprint)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        XCTAssertNil(json?["appStoreEnvironment"])
    }

    func testFirstLaunchReadsTheTokenWithinTwoSeconds() async throws {
        var timeouts: [TimeInterval] = []
        sut = manager(token: { timeouts.append($0); return "asa-token" })
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)

        XCTAssertEqual(timeouts, [2])
    }

    func testATokenReadOnFirstLaunchIsNotOwed() async throws {
        sut = manager(token: { _ in "asa-token" }, environment: "Production")
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)

        XCTAssertNil(mockStorageManager.deferredAppleAdsTokenAttempts)
    }

    func testAnUnreadEnvironmentIsOwedEvenWithAToken() async throws {
        // Without the environment the server can't tell a TestFlight install's test
        // payload from a real ad install — the environment goes out later
        sut = manager(token: { _ in "asa-token" })
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)

        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 0)
    }

    func testAnAnswerWithoutTheEnvironmentKeepsTheDebt() async throws {
        sut = manager(token: { _ in "fresh-token" })
        mockStorageManager.mockInstallId = "id"
        mockStorageManager.deferredAppleAdsTokenAttempts = 0
        let json = """
        {"installId":"id","retry":false,
         "installSource":{"source":"apple_search_ads","method":"apple_ads","pending":false,"campaignId":"542370539"}}
        """.data(using: .utf8)!
        mockNetworkManager.mockResponse = try JSONDecoder().decode(DeferredAppleAdsTokenResponse.self, from: json)

        let source = await sut.sendDeferredAppleAdsToken()

        XCTAssertEqual(source?.source, InstallSource.appleSearchAds)
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 1)
    }

    func testAnUnreadTokenIsOwedAndNothingIsSentWhenNothingIsOwed() async throws {
        mockNetworkManager.mockResponse = organic()

        _ = try await sut.reportInstall(attributionWindowHours: 168)
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 0)
        XCTAssertTrue(mockStorageManager.hasLaunchedCalled)

        mockStorageManager.deferredAppleAdsTokenAttempts = nil
        let none = await sut.sendDeferredAppleAdsToken()
        XCTAssertNil(none)
        XCTAssertEqual(mockNetworkManager.requestCount, 1)
    }

    func testTheNextLaunchSendsTheOwedTokenAndCachesTheSettledSource() async throws {
        // First launch: offline — no token
        var reads = 0
        sut = manager(token: { _ in reads += 1; return reads == 1 ? nil : "fresh-token" }, environment: "Production")
        mockNetworkManager.mockResponse = organic(installSource: InstallSource(source: InstallSource.unknown))
        _ = try await sut.reportInstall(attributionWindowHours: 168)
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 0)

        // Next launch: the install is cached, the owed token goes out
        mockStorageManager.mockIsFirstLaunch = false
        mockStorageManager.mockInstallId = "22222222-2222-4222-8222-222222222222"
        _ = try await sut.reportInstall(attributionWindowHours: 168)
        mockNetworkManager.mockResponse = try lateResponse(retry: false)
        let source = await sut.sendDeferredAppleAdsToken()

        XCTAssertEqual(mockNetworkManager.lastEndpoint, "/api/sdk/v1/install/22222222-2222-4222-8222-222222222222/apple-ads-token")
        XCTAssertEqual(mockNetworkManager.lastMethod, .post)
        let body = try XCTUnwrap(mockNetworkManager.lastBody as? DeferredAppleAdsToken)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]
        XCTAssertEqual(json?["adServicesToken"] as? String, "fresh-token")
        XCTAssertEqual(json?["appStoreEnvironment"] as? String, "Production")
        XCTAssertEqual(source?.source, InstallSource.appleSearchAds)
        XCTAssertEqual(source?.conversionType, "Download")
        XCTAssertEqual(mockStorageManager.savedInstallSource, source)
        XCTAssertNil(mockStorageManager.deferredAppleAdsTokenAttempts)
    }

    func testTheDeferredReadGetsLongerThanTheFirstLaunch() async throws {
        var timeouts: [TimeInterval] = []
        sut = manager(token: { timeouts.append($0); return nil })
        mockStorageManager.mockInstallId = "id"
        mockStorageManager.deferredAppleAdsTokenAttempts = 0

        _ = await sut.sendDeferredAppleAdsToken()

        XCTAssertEqual(timeouts, [10])
    }

    func testRetryKeepsTheDebtWhenTheInstallIsStillUnknown() async throws {
        sut = manager(token: { _ in "fresh-token" })
        mockStorageManager.mockInstallId = "id"
        mockStorageManager.deferredAppleAdsTokenAttempts = 1
        // The POST answers retry, and the follow-up GET can't decode this response type — still unknown
        mockNetworkManager.mockResponse = try lateResponse(retry: true, source: InstallSource.unknown)

        let source = await sut.sendDeferredAppleAdsToken()

        XCTAssertEqual(source?.source, InstallSource.unknown)
        XCTAssertEqual(mockNetworkManager.requestCount, 2)
        XCTAssertEqual(mockNetworkManager.lastEndpoint, "/api/sdk/v1/install/id/source")
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 2)
    }

    func testRetryPicksUpWhatTheServerSettledAfterwards() async throws {
        let network = SequencedNetworkManager()
        network.responses = [
            try lateResponse(retry: true, source: InstallSource.unknown),
            try JSONDecoder().decode(InstallSourceResponse.self, from: """
            {"installId":"id","installSource":{"source":"apple_search_ads","method":"apple_ads","pending":false,"campaignId":"542370539"}}
            """.data(using: .utf8)!),
        ]
        sut = AttributionManager(
            networkManager: network,
            storageManager: mockStorageManager,
            fingerprintCollector: mockFingerprintCollector,
            adServicesTokenProvider: { _ in "fresh-token" },
            appStoreEnvironmentProvider: { "Production" },
            deferredAppleAdsSettleDelay: 0
        )
        mockStorageManager.mockInstallId = "id"
        mockStorageManager.deferredAppleAdsTokenAttempts = 0

        let source = await sut.sendDeferredAppleAdsToken()

        XCTAssertEqual(network.endpoints, ["/api/sdk/v1/install/id/apple-ads-token", "/api/sdk/v1/install/id/source"])
        XCTAssertEqual(source?.source, InstallSource.appleSearchAds)
        XCTAssertEqual(mockStorageManager.savedInstallSource?.campaignId, "542370539")
        XCTAssertNil(mockStorageManager.deferredAppleAdsTokenAttempts)
    }

    func testAStillUnreadableTokenSendsNothingAndKeepsTheDebt() async throws {
        mockStorageManager.mockInstallId = "id"
        mockStorageManager.deferredAppleAdsTokenAttempts = 0

        let source = await sut.sendDeferredAppleAdsToken()

        XCTAssertNil(source)
        XCTAssertEqual(mockNetworkManager.requestCount, 0)
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 1)
    }

    func testANetworkFailureKeepsTheDebtButA4xxDropsIt() async throws {
        sut = manager(token: { _ in "fresh-token" })
        mockStorageManager.mockInstallId = "id"
        mockStorageManager.deferredAppleAdsTokenAttempts = 0

        mockNetworkManager.mockError = AppDoorError.networkError(NSError(domain: "test", code: -1009))
        _ = await sut.sendDeferredAppleAdsToken()
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 1)

        mockNetworkManager.mockError = AppDoorError.invalidResponse(statusCode: 500, message: nil)
        _ = await sut.sendDeferredAppleAdsToken()
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 2)

        // Timeouts and rate limits are passing, not a refusal
        mockNetworkManager.mockError = AppDoorError.invalidResponse(statusCode: 429, message: nil)
        _ = await sut.sendDeferredAppleAdsToken()
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 3)
        mockNetworkManager.mockError = AppDoorError.invalidResponse(statusCode: 408, message: nil)
        _ = await sut.sendDeferredAppleAdsToken()
        XCTAssertEqual(mockStorageManager.deferredAppleAdsTokenAttempts, 4)

        // An older server has no such endpoint
        mockNetworkManager.mockError = AppDoorError.invalidResponse(statusCode: 404, message: nil)
        _ = await sut.sendDeferredAppleAdsToken()
        XCTAssertNil(mockStorageManager.deferredAppleAdsTokenAttempts)
    }

    func testGivesUpAfterTheLastAttempt() async throws {
        sut = manager(token: { _ in "fresh-token" })
        mockStorageManager.mockInstallId = "id"
        mockStorageManager.deferredAppleAdsTokenAttempts = AttributionManager.deferredAppleAdsTokenAttempts

        let source = await sut.sendDeferredAppleAdsToken()

        XCTAssertNil(source)
        XCTAssertEqual(mockNetworkManager.requestCount, 0)
        XCTAssertNil(mockStorageManager.deferredAppleAdsTokenAttempts)
    }
}
