//
//  AdServicesToken.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation
#if canImport(AdServices)
import AdServices
#endif

/// Reads Apple's AdServices attribution token on first launch.
///
/// The token goes to the AppDoor server with the install report; the server
/// exchanges it with Apple's attribution API (https://api-adservices.apple.com/api/v1/)
/// and classifies the install as `apple_search_ads` when Apple attributes it.
/// It needs no ATT consent and is not fingerprinting. The token lives for 24
/// hours, so it is only read on first launch.
enum AdServicesToken {
    /// The token, or nil where it isn't available (Simulator, no network,
    /// unsupported platform) or when it takes longer than `timeout` — the
    /// install report (and the deferred deep link it returns) doesn't wait
    /// longer than that. Never throws. Runs off the main thread — the call can block.
    static func read(timeout: TimeInterval = 2) async -> String? {
        #if canImport(AdServices)
        if #available(iOS 14.3, macOS 11.1, *) {
            return await readWithin(timeout: timeout) { try AAAttribution.attributionToken() }
        }
        #endif
        return nil
    }

    /// Runs `read` off the current task and returns its non-empty result, or nil
    /// when it throws or doesn't finish within `timeout` (the blocked read is left
    /// to finish on its own).
    @available(iOS 13.0, macOS 10.15, *)
    static func readWithin(timeout: TimeInterval, _ read: @escaping @Sendable () throws -> String) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let once = ResumeOnce(continuation)
            Task.detached(priority: .utility) {
                do {
                    let token = try read()
                    once.resume(token.isEmpty ? nil : token)
                } catch {
                    AppDoorLogger.log("AdServices token unavailable: \(error)")
                    once.resume(nil)
                }
            }
            Task.detached {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if once.resume(nil) {
                    AppDoorLogger.log("AdServices token timed out after \(timeout)s")
                }
            }
        }
    }
}

/// Resumes a continuation once — whichever of the token read and the timeout finishes first.
@available(iOS 13.0, macOS 10.15, *)
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String?, Never>?

    init(_ continuation: CheckedContinuation<String?, Never>) {
        self.continuation = continuation
    }

    /// True when this call resumed the continuation.
    @discardableResult
    func resume(_ value: String?) -> Bool {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(returning: value)
        return c != nil
    }
}
