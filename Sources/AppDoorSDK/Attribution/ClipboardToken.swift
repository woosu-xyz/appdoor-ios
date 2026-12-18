//
//  ClipboardToken.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// The two pasteboard reads the deferred click id needs — the general pasteboard
/// in the app, a fake in tests.
protocol ClipboardPasteboard: Sendable {
    /// Whether the first item is a string that consists of a URL. Shows no paste prompt.
    func hasProbableWebURL() async -> Bool

    /// The first item's string. On iOS 16+ this shows the "Allow Paste" prompt and
    /// blocks the calling thread until the user answers; nil or empty when denied.
    func string() -> String?
}

/// How the first launch read the clipboard — reported as `clipboardResult` so the
/// server can count how often the paste prompt shows on installs without a token.
/// It is what the SDK did, not a judgement of the content: `other` means the
/// token parser found no click id in what was read.
enum ClipboardResult: String, Equatable {
    /// The first item isn't a URL, so the value wasn't read — no prompt
    case noURL = "no_url"
    /// The value was read and carried our click id
    case token
    /// The value was read (the paste prompt showed) and carried no click id
    case other
    /// The value was read and came back empty — the user denied the paste prompt
    case deniedOrEmpty = "denied_or_empty"
}

/// What the first launch got from the clipboard
struct ClipboardRead: Equatable {
    let clickId: String?
    let result: ClipboardResult
}

/// Reads the deterministic deferred-deep-link hand-off token from the iOS
/// clipboard — the Apple-compliant analogue of Android's Play Install Referrer.
///
/// At click time the web interstitial writes a URL carrying `apd_cid=<clickId>`
/// to the clipboard on the user's tap; on first launch the SDK reads it back and
/// the server resolves the click id to an exact 1:1 attribution — no
/// fingerprinting, which Apple prohibits on iOS.
enum ClipboardToken {
    /// Extract the `apd_cid` UUID from a clipboard token (a URL or bare token).
    static func parseClickId(_ value: String?) -> String? {
        guard let value = value, !value.isEmpty else { return nil }
        let pattern = "apd_cid=([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        guard let match = regex.firstMatch(in: value, options: [], range: range),
              let captured = Range(match.range(at: 1), in: value) else {
            return nil
        }
        return String(value[captured])
    }

    /// Where the value read waits for the user's answer to the paste prompt — its
    /// own thread, never the main thread (that froze the app for as long as the
    /// prompt was up: Sentry NAELUM-IOS-C) nor a Swift concurrency pool thread.
    private static let readQueue = DispatchQueue(label: "app.appdoor.sdk.clipboard", qos: .userInitiated)

    /// Read the deferred click id from `pasteboard`.
    ///
    /// Prompt hygiene: the value is read only when the first item is a URL, checked
    /// with pattern detection, which shows no prompt. Apple offers nothing between
    /// that and reading the value — `detectValues` prompts too — so any URL on the
    /// clipboard (ours or not) leads to the iOS 16+ "Allow Paste" prompt; text,
    /// images or an empty clipboard don't. If the user denies it, the value is
    /// empty and the install simply stays organic.
    ///
    /// Main thread: `UIPasteboard` isn't main-actor isolated (it's `Sendable`), and
    /// the value read blocks until the user answers, so it runs on `readQueue`.
    /// Never throws.
    @available(iOS 13.0, macOS 10.15, *)
    static func read(from pasteboard: ClipboardPasteboard) async -> ClipboardRead {
        guard await pasteboard.hasProbableWebURL() else {
            return ClipboardRead(clickId: nil, result: .noURL)
        }
        let value: String? = await withCheckedContinuation { continuation in
            readQueue.async {
                continuation.resume(returning: pasteboard.string())
            }
        }
        guard let value = value, !value.isEmpty else {
            return ClipboardRead(clickId: nil, result: .deniedOrEmpty)
        }
        guard let clickId = parseClickId(value) else {
            return ClipboardRead(clickId: nil, result: .other)
        }
        return ClipboardRead(clickId: clickId, result: .token)
    }

    #if canImport(UIKit)
    /// Read the deferred click id from the general pasteboard.
    @available(iOS 13.0, macOS 10.15, *)
    static func read() async -> ClipboardRead? {
        await read(from: SystemPasteboard(.general))
    }
    #else
    /// Non-UIKit platforms (e.g. macOS) have no UIPasteboard deferred path.
    static func read() async -> ClipboardRead? { nil }
    #endif
}

#if canImport(UIKit)
/// A system pasteboard — the general one in the app.
///
/// Apple: "Because this method only gives an indication of whether a pasteboard
/// item matches a particular pattern and doesn't allow the app to access the
/// contents, the system doesn't notify the user" (`detectPatterns`), while
/// `detectValues` and `string` give access to the contents, so they notify.
struct SystemPasteboard: ClipboardPasteboard {
    private let pasteboard: UIPasteboard

    init(_ pasteboard: UIPasteboard) {
        self.pasteboard = pasteboard
    }

    func hasProbableWebURL() async -> Bool {
        let patterns = try? await pasteboard.detectedPatterns(for: [\.probableWebURL])
        return patterns?.contains(\UIPasteboard.DetectedValues.probableWebURL) ?? false
    }

    func string() -> String? {
        pasteboard.string
    }
}
#endif
