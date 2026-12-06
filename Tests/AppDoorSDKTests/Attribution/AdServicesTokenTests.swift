//
//  AdServicesTokenTests.swift
//  AppDoorSDKTests
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

@testable import AppDoorSDK
import XCTest

final class AdServicesTokenTests: XCTestCase {
    struct ReadFailed: Error {}

    func testReturnsTheToken() async {
        let token = await AdServicesToken.readWithin(timeout: 2) { "token-abc" }
        XCTAssertEqual(token, "token-abc")
    }

    func testEmptyOrThrowingReadIsNil() async {
        let empty = await AdServicesToken.readWithin(timeout: 2) { "" }
        XCTAssertNil(empty)
        let failed = await AdServicesToken.readWithin(timeout: 2) { throw ReadFailed() }
        XCTAssertNil(failed)
    }

    func testBlockedReadGivesUpAtTheTimeout() async {
        let started = Date()
        let token = await AdServicesToken.readWithin(timeout: 0.2) {
            Thread.sleep(forTimeInterval: 2)
            return "too-late"
        }
        XCTAssertNil(token)
        XCTAssertLessThan(Date().timeIntervalSince(started), 1.5)
    }
}
