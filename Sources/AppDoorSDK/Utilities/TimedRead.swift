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
    /// Runs `read` off the current task and returns its result, or nil when it
    /// doesn't finish within `timeout` (the blocked read is left to finish on its own).
    static func value<Value: Sendable>(
        timeout: TimeInterval,
        _ read: @escaping @Sendable () async -> Value
    ) async -> Value? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Value?, Never>) in
            let once = ResumeOnce(continuation)
            Task.detached(priority: .utility) {
                once.resume(await read())
            }
            Task.detached {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                once.resume(nil)
            }
        }
    }

    /// Runs `read` off the current task and returns its non-empty result, or nil
    /// when it throws or doesn't finish within `timeout` (the blocked read is left
    /// to finish on its own). `label` names the value in debug logs.
    static func string(
        timeout: TimeInterval,
        label: String,
        _ read: @escaping @Sendable () async throws -> String
    ) async -> String? {
        let result = await value(timeout: timeout) { () -> String? in
            do {
                let value = try await read()
                return value.isEmpty ? nil : value
            } catch {
                AppDoorLogger.log("\(label) unavailable: \(error)")
                return nil
            }
        }
        guard let result else {
            AppDoorLogger.log("\(label) timed out after \(timeout)s")
            return nil
        }
        return result
    }
}

/// One read shared by every caller in this process: the first caller starts it,
/// later callers wait on the same read — each within its own timeout. The result,
/// success or failure, stands for the rest of the process.
@available(iOS 13.0, macOS 10.15, *)
final class SharedRead<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private let read: @Sendable () async -> Value
    private var task: Task<Value, Never>?

    init(_ read: @escaping @Sendable () async -> Value) {
        self.read = read
    }

    /// The read's result, or nil when it isn't done within `timeout` — it keeps
    /// running, and a later call picks it up.
    func value(timeout: TimeInterval) async -> Value? {
        let task = started()
        return await TimedRead.value(timeout: timeout) { await task.value }
    }

    /// The read, started by the first caller
    private func started() -> Task<Value, Never> {
        lock.lock()
        defer { lock.unlock() }
        if let task = task {
            return task
        }
        let task = Task.detached(priority: .utility, operation: read)
        self.task = task
        return task
    }
}

/// Resumes a continuation once — whichever of the read and the timeout finishes first.
@available(iOS 13.0, macOS 10.15, *)
private final class ResumeOnce<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value?, Never>?

    init(_ continuation: CheckedContinuation<Value?, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: Value?) {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(returning: value)
    }
}
