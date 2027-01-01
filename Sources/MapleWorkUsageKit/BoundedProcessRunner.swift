import Foundation
import os

/// Runs one known executable with literal arguments. No shell, no PATH lookup,
/// no stdin, sanitized environment, bounded stdout, discarded stderr, timeout.
enum BoundedProcessRunner {
    private struct ReadState: Sendable {
        var stdout = Data()
        var stdoutOverflow = false
    }

    static func run(
        executable: URL,
        arguments: [String],
        timeout: TimeInterval = 10,
        maxStdoutBytes: Int = 128 * 1024,
        postLaunchCheck: (@Sendable (Int32) -> Bool)? = nil
    ) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let output = try runSync(
                        executable: executable,
                        arguments: arguments,
                        timeout: timeout,
                        maxStdoutBytes: maxStdoutBytes,
                        postLaunchCheck: postLaunchCheck
                    )
                    continuation.resume(returning: output)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func runSync(
        executable: URL,
        arguments: [String],
        timeout: TimeInterval,
        maxStdoutBytes: Int,
        postLaunchCheck: (@Sendable (Int32) -> Bool)?
    ) throws -> Data {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
        process.environment = sanitizedEnvironment()
        process.standardInput = FileHandle.nullDevice

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }

        do {
            try process.run()
        } catch {
            throw UsageError.launchFailed
        }

        // The parent must close its copies of the write ends or the readers
        // never observe EOF when the child exits.
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()

        if let postLaunchCheck, !postLaunchCheck(process.processIdentifier) {
            stop(process, exited: exited)
            try? stdoutPipe.fileHandleForReading.close()
            try? stderrPipe.fileHandleForReading.close()
            throw UsageError.signatureInvalid
        }

        let state = OSAllocatedUnfairLock(initialState: ReadState())
        let readers = DispatchGroup()
        let stdoutReader = stdoutPipe.fileHandleForReading
        let stderrReader = stderrPipe.fileHandleForReading
        let byteLimit = max(0, maxStdoutBytes)

        func startReader(_ handle: FileHandle, storesOutput: Bool) {
            readers.enter()
            DispatchQueue.global(qos: .utility).async {
                defer {
                    try? handle.close()
                    readers.leave()
                }
                while true {
                    let chunk: Data?
                    do {
                        chunk = try handle.read(upToCount: 4_096)
                    } catch {
                        break
                    }
                    guard let chunk, !chunk.isEmpty else { break }
                    if storesOutput {
                        state.withLock { mutable in
                            if mutable.stdout.count + chunk.count <= byteLimit {
                                mutable.stdout.append(chunk)
                            } else {
                                mutable.stdoutOverflow = true
                            }
                        }
                    }
                }
            }
        }

        startReader(stdoutReader, storesOutput: true)
        startReader(stderrReader, storesOutput: false)

        enum StopReason {
            case none
            case timedOut
            case outputOverflow
        }

        // Poll a short slice instead of waiting for the whole timeout. That
        // lets an output-cap breach stop the child within one slice while
        // still waiting on the process's own exit semaphore in the usual case.
        let deadline = Date().addingTimeInterval(max(0.05, timeout))
        var stopReason: StopReason = .none
        while true {
            if exited.wait(timeout: .now() + 0.01) == .success { break }

            if state.withLock({ $0.stdoutOverflow }) {
                stopReason = .outputOverflow
                stop(process, exited: exited)
                break
            }

            if Date() >= deadline {
                stopReason = .timedOut
                stop(process, exited: exited)
                break
            }
        }

        let readersFinished = readers.wait(timeout: .now() + 1.0) == .success
        if !readersFinished {
            // A descendant may still hold a pipe open. Close our ends so the
            // detached readers cannot outlive this call indefinitely.
            try? stdoutReader.close()
            try? stderrReader.close()
            _ = readers.wait(timeout: .now() + 1.0)
        }

        let (stdout, overflow) = state.withLock { ($0.stdout, $0.stdoutOverflow) }

        if overflow || stopReason == .outputOverflow { throw UsageError.outputTooLarge }
        if stopReason == .timedOut { throw UsageError.timedOut }
        if !readersFinished { throw UsageError.timedOut }
        guard process.terminationStatus == 0 else {
            throw UsageError.commandFailed(exitCode: process.terminationStatus)
        }
        return stdout
    }

    private static func stop(_ process: Process, exited: DispatchSemaphore) {
        process.terminate()
        if exited.wait(timeout: .now() + 1.0) == .timedOut {
            process.interrupt()
            if exited.wait(timeout: .now() + 1.0) == .timedOut {
                _ = kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1.0)
            }
        }
    }

    /// Child processes get only what the official CLI needs to find the local
    /// Maple state. No PATH, shell hooks, proxies, or unrelated secrets.
    static func sanitizedEnvironment(
        from source: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        let allowedKeys = [
            "HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "LC_ALL", "TZ",
            "__CF_USER_TEXT_ENCODING",
        ]
        var environment: [String: String] = [:]
        for key in allowedKeys {
            if let value = source[key], !value.isEmpty {
                environment[key] = value
            }
        }
        if environment["HOME"] == nil {
            environment["HOME"] = FileManager.default.homeDirectoryForCurrentUser.path
        }
        if environment["TMPDIR"] == nil {
            environment["TMPDIR"] = NSTemporaryDirectory()
        }
        if environment["LANG"] == nil {
            environment["LANG"] = "en_US.UTF-8"
        }
        return environment
    }
}
