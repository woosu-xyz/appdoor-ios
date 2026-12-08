//
//  TimedRead.swift
//  AppDoorSDK
//
//  Copyright (c) 2025 AppDoor
//  Licensed under the MIT License
//

import Foundation

/// Reads a value off the current task without waiting longer than a timeout —
/// for system calls on the first-launch path (AdServices token, App Store
/// environment) that can block on the network.
@available(iOS 13.0, macOS 10.15, *)
enum TimedRead {
    /// Runs `read` off the current task and returns its non-empty result, or nil
    /// when it throws or doesn't finish within `timeout` (the blocked read is left
    /// to finish on its own). `label` names the value in debug logs.
    static func string(
        timeout: TimeInterval,
        label: String,
        _ read: @escaping @Sendable () async throws -> String
    ) async -> String? {
        await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
            let once = ResumeOnce(continuation)
            Task.detached(priority: .utility) {
                do {
                    let value = try await read()
                    once.resume(value.isEmpty ? nil : value)
                } catch {
                    AppDoorLogger.log("\(label) unavailable: \(error)")
                    once.resume(nil)
                }
            }
            Task.detached {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if once.resume(nil) {
                    AppDoorLogger.log("\(label) timed out after \(timeout)s")
                }
            }
        }
    }
}

/// Resumes a continuation once — whichever of the read and the timeout finishes first.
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
