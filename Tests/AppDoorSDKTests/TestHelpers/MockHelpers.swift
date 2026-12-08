//
//  MockHelpers.swift
//  AppDoorSDKTests
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation
@testable import AppDoorSDK

// MARK: - Mock Network Manager

@available(iOS 13.0, macOS 10.15, *)
class MockNetworkManager: NetworkManagerProtocol {
    var mockResponse: Any?
    var mockError: Error?
    var lastEndpoint: String?
    var lastMethod: HTTPMethod?
    var lastBody: Any?
    var requestCount = 0

    func request<T: Decodable>(
        endpoint: String,
        method: HTTPMethod,
        body: Encodable?,
        headers: [String: String]? = nil
    ) async throws -> T {
        lastEndpoint = endpoint
        lastMethod = method
        lastBody = body
        requestCount += 1

        if let error = mockError {
            throw error
        }

        guard let mockResponse = mockResponse else {
            throw AppDoorError.invalidResponse(statusCode: nil, message: "No mock response")
        }

        // Try direct cast first
        if let response = mockResponse as? T {
            return response
        }

        throw AppDoorError.invalidResponse(statusCode: nil, message: "Mock response type mismatch")
    }
}

/// Answers each request with the next queued response (or throws it, when it's an
/// error), in order
@available(iOS 13.0, macOS 10.15, *)
class SequencedNetworkManager: NetworkManagerProtocol {
    var responses: [Any] = []
    var endpoints: [String] = []
    var bodies: [Encodable?] = []

    /// The request bodies as JSON objects
    func jsonBodies() throws -> [[String: Any]] {
        try bodies.map { body in
            guard let body = body else { return [:] }
            return try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any] ?? [:]
        }
    }

    func request<T: Decodable>(
        endpoint: String,
        method: HTTPMethod,
        body: Encodable?,
        headers: [String: String]? = nil
    ) async throws -> T {
        endpoints.append(endpoint)
        bodies.append(body)
        if let error = responses.first as? Error {
            responses.removeFirst()
            throw error
        }
        guard !responses.isEmpty, let response = responses.removeFirst() as? T else {
            throw AppDoorError.invalidResponse(statusCode: nil, message: "No queued response")
        }
        return response
    }
}

// MARK: - Mock Storage Manager

class MockStorageManager: StorageManagerProtocol {
    var savedInstallId: String?
    var savedInstallData: DeepLinkData?
    var hasLaunchedCalled = false
    var clearAllCalled = false

    var mockInstallId: String?
    var mockInstallData: DeepLinkData?
    var mockIsFirstLaunch = true

    func saveInstallId(_ installId: String) {
        savedInstallId = installId
    }

    func saveInstallData(_ data: DeepLinkData) {
        savedInstallData = data
    }

    func setHasLaunched() {
        hasLaunchedCalled = true
    }

    func getInstallId() -> String? {
        mockInstallId
    }

    func getInstallData() -> DeepLinkData? {
        mockInstallData
    }

    var savedInstallSource: InstallSource?

    func saveInstallSource(_ source: InstallSource) {
        savedInstallSource = source
    }

    func getInstallSource() -> InstallSource? {
        savedInstallSource
    }

    var deferredAppleAdsTokenAttempts: Int?

    func getDeferredAppleAdsTokenAttempts() -> Int? {
        deferredAppleAdsTokenAttempts
    }

    func setDeferredAppleAdsTokenAttempts(_ attempts: Int?) {
        deferredAppleAdsTokenAttempts = attempts
    }

    var deferredAppleShare: DeferredAppleShare?

    func getDeferredAppleShare() -> DeferredAppleShare? {
        deferredAppleShare
    }

    func setDeferredAppleShare(_ share: DeferredAppleShare?) {
        deferredAppleShare = share
    }

    func isFirstLaunch() -> Bool {
        mockIsFirstLaunch
    }

    func clearAll() {
        clearAllCalled = true
    }
}

// MARK: - Mock Fingerprint Collector

class MockFingerprintCollector: FingerprintCollectorProtocol {
    var collectCalled = false
    var lastAttributionWindow: Int?
    var lastDeviceId: String?
    var lastAppToken: String?

    func collectFingerprint(
        attributionWindowHours: Int,
        deviceId: String? = nil,
        appToken: String? = nil
    ) -> DeviceFingerprint {
        collectCalled = true
        lastAttributionWindow = attributionWindowHours
        lastDeviceId = deviceId
        lastAppToken = appToken

        return DeviceFingerprint(
            userAgent: "TestApp/1.0 iOS/15.0",
            timezone: "America/New_York",
            language: "en-US",
            screenWidth: 1170,
            screenHeight: 2532,
            platform: "iOS",
            platformVersion: "15.0",
            appVersion: "1.0.0",
            deviceId: deviceId,
            attributionWindowHours: attributionWindowHours,
            appToken: appToken,
            sdkName: SDKInfo.name,
            sdkVersion: SDKInfo.version
        )
    }
}
