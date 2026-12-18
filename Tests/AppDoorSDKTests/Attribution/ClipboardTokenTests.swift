//
//  ClipboardTokenTests.swift
//  AppDoorSDKTests
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

@testable import AppDoorSDK
import XCTest
#if canImport(UIKit)
import UIKit
#endif

@available(iOS 13.0, macOS 10.15, *)
final class ClipboardTokenTests: XCTestCase {
    private let uuid = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

    func testParsesClickIdFromInterstitialURLToken() {
        XCTAssertEqual(
            ClipboardToken.parseClickId("https://appdoor.app/_hlcb?apd_cid=\(uuid)"),
            uuid
        )
    }

    func testParsesClickIdRegardlessOfSurroundingParams() {
        XCTAssertEqual(
            ClipboardToken.parseClickId("https://x.io/_hlcb?utm_source=a&apd_cid=\(uuid)&b=1"),
            uuid
        )
    }

    func testAcceptsBareToken() {
        XCTAssertEqual(ClipboardToken.parseClickId("apd_cid=\(uuid)"), uuid)
    }

    func testReturnsNilForUnrelatedContent() {
        XCTAssertNil(ClipboardToken.parseClickId("just some copied text"))
        XCTAssertNil(ClipboardToken.parseClickId("https://example.com/page"))
    }

    func testReturnsNilForEmptyOrMissingInput() {
        // Mirrors the iOS paste-denied case (empty string) and no-clipboard case.
        XCTAssertNil(ClipboardToken.parseClickId(""))
        XCTAssertNil(ClipboardToken.parseClickId(nil))
    }

    func testDoesNotMatchMalformedClickId() {
        XCTAssertNil(ClipboardToken.parseClickId("apd_cid=not-a-uuid"))
    }

    // MARK: - Reading the pasteboard

    /// NAELUM-IOS-C (App Hang Fully Blocked): the value read waits for the user's
    /// answer to the paste prompt, so it must not run on the main thread — even when
    /// the caller is on the main actor, as the app's launch code is.
    @MainActor
    func testReadsTheValueOffTheMainThreadAndTheMainThreadKeepsRunning() async {
        let pasteboard = FakePasteboard(hasURL: true, value: "https://link.nelloom.app/_hlcb?apd_cid=\(uuid)")

        let read = await ClipboardToken.read(from: pasteboard)

        XCTAssertEqual(read, ClipboardRead(clickId: uuid, result: .token))
        XCTAssertEqual(pasteboard.valueReads, 1)
        XCTAssertEqual(pasteboard.readOnMainThread, false, "the paste prompt would freeze the app")
        XCTAssertEqual(pasteboard.mainThreadRanDuringRead, true, "the main thread was blocked while the prompt was up")
    }

    /// No URL on the clipboard (an organic install, or a token that never got
    /// written): only pattern detection runs, which shows no paste prompt.
    func testWithoutAURLTheValueIsNeverRead() async {
        let pasteboard = FakePasteboard(hasURL: false, value: "apd_cid=\(uuid)")

        let read = await ClipboardToken.read(from: pasteboard)

        XCTAssertEqual(read, ClipboardRead(clickId: nil, result: .noURL))
        XCTAssertEqual(pasteboard.valueReads, 0, "reading the value shows the paste prompt")
    }

    func testPasteDeniedStaysOrganic() async {
        // iOS returns an empty string when the user taps "Don't Allow Paste"
        let pasteboard = FakePasteboard(hasURL: true, value: "")

        let read = await ClipboardToken.read(from: pasteboard)

        XCTAssertEqual(read, ClipboardRead(clickId: nil, result: .deniedOrEmpty))
        XCTAssertEqual(pasteboard.valueReads, 1)
    }

    func testDeniedAsNilStaysOrganicToo() async {
        let pasteboard = FakePasteboard(hasURL: true, value: nil)

        let read = await ClipboardToken.read(from: pasteboard)

        XCTAssertEqual(read, ClipboardRead(clickId: nil, result: .deniedOrEmpty))
    }

    /// Someone else's URL on the clipboard: the prompt showed and got nothing —
    /// the case the server counts as `other`
    func testAURLWithoutOurTokenIsOther() async {
        let pasteboard = FakePasteboard(hasURL: true, value: "https://example.com/some/article")

        let read = await ClipboardToken.read(from: pasteboard)

        XCTAssertEqual(read, ClipboardRead(clickId: nil, result: .other))
        XCTAssertEqual(pasteboard.valueReads, 1)
    }

    func testResultsGoOutAsTheServersValues() {
        XCTAssertEqual(ClipboardResult.noURL.rawValue, "no_url")
        XCTAssertEqual(ClipboardResult.token.rawValue, "token")
        XCTAssertEqual(ClipboardResult.other.rawValue, "other")
        XCTAssertEqual(ClipboardResult.deniedOrEmpty.rawValue, "denied_or_empty")
    }

    #if canImport(UIKit)
    /// A real pasteboard end to end, called from the main actor. A named pasteboard
    /// of this process shows no paste prompt (the general one would, for what the
    /// host Mac put there).
    @MainActor
    func testSystemPasteboardReadsTheToken() async throws {
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        pasteboard.string = "https://link.nelloom.app/_hlcb?apd_cid=\(uuid)"

        let read = await ClipboardToken.read(from: SystemPasteboard(pasteboard))

        XCTAssertEqual(read, ClipboardRead(clickId: uuid, result: .token))
    }

    @MainActor
    func testSystemPasteboardWithTextOnlyIsNotRead() async {
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        pasteboard.string = "apd_cid=\(uuid) — not a URL"

        let hasURL = await SystemPasteboard(pasteboard).hasProbableWebURL()

        XCTAssertFalse(hasURL)
    }
    #endif
}

/// Stands in for the general pasteboard: records how the value is read.
private final class FakePasteboard: ClipboardPasteboard, @unchecked Sendable {
    private let hasURL: Bool
    private let value: String?
    private let lock = NSLock()
    private var reads = 0
    private var onMainThread: Bool?
    private var mainThreadRan: Bool?

    init(hasURL: Bool, value: String?) {
        self.hasURL = hasURL
        self.value = value
    }

    var valueReads: Int { locked { reads } }
    var readOnMainThread: Bool? { locked { onMainThread } }
    var mainThreadRanDuringRead: Bool? { locked { mainThreadRan } }

    func hasProbableWebURL() async -> Bool {
        hasURL
    }

    /// Holds the read like the paste prompt does, until the main thread runs
    /// something (or 2 seconds pass — what a blocked main thread gets).
    func string() -> String? {
        let mainRan = DispatchSemaphore(value: 0)
        DispatchQueue.main.async { mainRan.signal() }
        let isMain = Thread.isMainThread
        let ran = isMain ? false : mainRan.wait(timeout: .now() + 2) == .success
        locked {
            reads += 1
            onMainThread = isMain
            mainThreadRan = ran
        }
        return value
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
