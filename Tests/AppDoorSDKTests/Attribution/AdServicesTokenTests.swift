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
        let token = await TimedRead.string(timeout: 2, label: "test") { "token-abc" }
        XCTAssertEqual(token, "token-abc")
    }

    func testEmptyOrThrowingReadIsNil() async {
        let empty = await TimedRead.string(timeout: 2, label: "test") { "" }
        XCTAssertNil(empty)
        let failed = await TimedRead.string(timeout: 2, label: "test") { throw ReadFailed() }
        XCTAssertNil(failed)
    }

    func testBlockedReadGivesUpAtTheTimeout() async {
        let started = Date()
        let token = await TimedRead.string(timeout: 0.2, label: "test") {
            Thread.sleep(forTimeInterval: 2)
            return "too-late"
        }
        XCTAssertNil(token)
        XCTAssertLessThan(Date().timeIntervalSince(started), 1.5)
    }
}
