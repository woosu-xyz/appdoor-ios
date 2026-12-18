//
//  AppStoreEnvironmentTests.swift
//  AppDoorSDKTests
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import XCTest
#if canImport(StoreKit)
import StoreKit
#endif
@testable import AppDoorSDK

/// Counts how often the shared read was started
private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }
}

@available(iOS 13.0, macOS 10.15, *)
final class AppStoreEnvironmentTests: XCTestCase {

    // MARK: - One StoreKit call per launch

    func testALaterCallerWaitsOnTheSameReadInsteadOfAskingAgain() async {
        // StoreKit is slower than the first launch's 2 seconds: the report goes without
        // it, and the deferred delivery right after picks up the same call's answer.
        let calls = Counter()
        let read = SharedRead<AppStoreEnvironmentRead> {
            calls.increment()
            try? await Task.sleep(nanoseconds: 300_000_000)
            return .read("Sandbox")
        }

        let first = await read.value(timeout: 0.05)
        let later = await read.value(timeout: 5)

        XCTAssertNil(first)
        XCTAssertEqual(later, .read("Sandbox"))
        XCTAssertEqual(calls.value, 1)
    }

    func testAFailedReadStandsForTheRestOfTheLaunch() async {
        // A second AppTransaction.shared right after a failure is throttled — it isn't asked again
        let calls = Counter()
        let read = SharedRead<AppStoreEnvironmentRead> {
            calls.increment()
            return .failed("StoreKitError.unknown")
        }

        let first = await read.value(timeout: 2)
        let later = await read.value(timeout: 10)

        XCTAssertEqual(first, .failed("StoreKitError.unknown"))
        XCTAssertEqual(later, .failed("StoreKitError.unknown"))
        XCTAssertEqual(calls.value, 1)
    }

    func testCallersTogetherStartOneRead() async {
        let calls = Counter()
        let read = SharedRead<AppStoreEnvironmentRead> {
            calls.increment()
            try? await Task.sleep(nanoseconds: 100_000_000)
            return .read("Production")
        }

        async let a = read.value(timeout: 5)
        async let b = read.value(timeout: 5)
        let results = await [a, b]

        XCTAssertEqual(results, [.read("Production"), .read("Production")])
        XCTAssertEqual(calls.value, 1)
    }

    func testTimedReadGivesNilOnlyOnTimeout() async {
        let slow = await TimedRead.value(timeout: 0.05) { () -> String? in
            try? await Task.sleep(nanoseconds: 500_000_000)
            return "late"
        }
        let failed = await TimedRead.value(timeout: 1) { () -> String? in nil }

        XCTAssertNil(slow)
        XCTAssertEqual(failed, .some(nil))
    }

    // MARK: - Why there is no environment

    func testAFailureIsCappedForTheServer() {
        XCTAssertEqual(AppStoreEnvironmentRead.failed(String(repeating: "x", count: 300)).failure?.count, 200)
        XCTAssertEqual(AppStoreEnvironmentRead.timedOut, .failed("timeout"))
    }

    func testAnErrorIsNamedByItsDomainAndCodeWithoutItsMessage() {
        let underlying = NSError(domain: "ASDErrorDomain", code: 509, userInfo: [NSLocalizedDescriptionKey: "No active account"])
        let error = NSError(domain: "AMSErrorDomain", code: 100, userInfo: [
            NSLocalizedDescriptionKey: "Authentication Failed",
            NSUnderlyingErrorKey: underlying,
        ])

        XCTAssertEqual(AppStoreEnvironment.describe(error), "AMSErrorDomain 100 · ASDErrorDomain 509")
    }

    #if canImport(StoreKit)
    func testAStoreKitErrorIsNamedByItsCase() throws {
        guard #available(iOS 15.0, macOS 12.0, *) else { throw XCTSkip("StoreKitError needs iOS 15 / macOS 12") }

        XCTAssertEqual(AppStoreEnvironment.describe(StoreKitError.unknown), "StoreKitError.unknown")
        XCTAssertEqual(AppStoreEnvironment.describe(StoreKitError.notEntitled), "StoreKitError.notEntitled")
        XCTAssertEqual(
            AppStoreEnvironment.describe(StoreKitError.networkError(URLError(.notConnectedToInternet))),
            "StoreKitError.networkError · NSURLErrorDomain -1009"
        )
        XCTAssertEqual(
            AppStoreEnvironment.describe(StoreKitError.systemError(NSError(domain: "ASDErrorDomain", code: 509))),
            "StoreKitError.systemError · ASDErrorDomain 509"
        )
    }
    #endif

    // MARK: - Body of …/app-store-environment

    func testTheBodyCarriesTheEnvironmentOrWhyNot() throws {
        func json(_ read: AppStoreEnvironmentRead) throws -> [String: String] {
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(DeferredAppStoreEnvironment(read))) as? [String: String] ?? [:]
        }

        XCTAssertEqual(try json(.read("Sandbox")), ["appStoreEnvironment": "Sandbox"])
        XCTAssertEqual(try json(.failed("StoreKitError.unknown")), ["appStoreEnvironmentError": "StoreKitError.unknown"])
    }

    func testTheResponseSaysWhetherTheServerKnowsTheEnvironment() throws {
        let known = try JSONDecoder().decode(DeferredAppStoreEnvironmentResponse.self, from: Data("""
        {"installId":"id","installSource":{"source":"unknown","method":"none","pending":false,"appStoreEnvironment":"Sandbox"},
         "appStoreEnvironment":"Sandbox"}
        """.utf8))
        let unknown = try JSONDecoder().decode(DeferredAppStoreEnvironmentResponse.self, from: Data("""
        {"installId":"id","installSource":null,"appStoreEnvironment":null}
        """.utf8))

        XCTAssertEqual(known.appStoreEnvironment, "Sandbox")
        XCTAssertEqual(known.installSource?.appStoreEnvironment, "Sandbox")
        XCTAssertNil(unknown.appStoreEnvironment)
        XCTAssertNil(unknown.installSource)
    }
}
