import Foundation
import Testing
@testable import MapleWorkUsageKit

private func capturedError<T>(_ operation: () async throws -> T) async -> UsageError? {
    do {
        _ = try await operation()
        return nil
    } catch let error as UsageError {
        return error
    } catch {
        return .unavailable
    }
}

@Test("Child environment is allowlisted and drops secrets and PATH")
func environmentIsAllowlisted() {
    let env = BoundedProcessRunner.sanitizedEnvironment(from: [
        "HOME": "/Users/example",
        "USER": "example",
        "LANG": "en_US.UTF-8",
        "PATH": "/tmp/evil:/usr/bin",
        "MAPLE_SESSION_TOKEN": "secret",
        "DYLD_INSERT_LIBRARIES": "/tmp/evil.dylib",
        "HTTP_PROXY": "http://evil.example",
    ])

    #expect(env["HOME"] == "/Users/example")
    #expect(env["USER"] == "example")
    #expect(env["LANG"] == "en_US.UTF-8")
    #expect(env["PATH"] == nil)
    #expect(env["MAPLE_SESSION_TOKEN"] == nil)
    #expect(env["DYLD_INSERT_LIBRARIES"] == nil)
    #expect(env["HTTP_PROXY"] == nil)
}

@Test("Child environment supplies safe defaults")
func environmentDefaults() {
    let env = BoundedProcessRunner.sanitizedEnvironment(from: [:])
    #expect(env["HOME"]?.isEmpty == false)
    #expect(env["TMPDIR"]?.isEmpty == false)
    #expect(env["LANG"] == "en_US.UTF-8")
}

@Test("Process runner returns bounded stdout")
func processReturnsOutput() async throws {
    let data = try await BoundedProcessRunner.run(
        executable: URL(fileURLWithPath: "/usr/bin/printf"),
        arguments: ["hello"],
        timeout: 2,
        maxStdoutBytes: 5
    )
    #expect(String(decoding: data, as: UTF8.self) == "hello")
}

@Test("Process runner rejects output above its cap")
func processRejectsOversizedOutput() async {
    let error = await capturedError {
        try await BoundedProcessRunner.run(
            executable: URL(fileURLWithPath: "/usr/bin/printf"),
            arguments: ["hello"],
            timeout: 2,
            maxStdoutBytes: 4
        )
    }
    #expect(error == .outputTooLarge)
}

@Test("Process runner stops an endless writer promptly on overflow")
func processStopsPromptlyOnOverflow() async {
    let clock = ContinuousClock()
    let started = clock.now
    let error = await capturedError {
        try await BoundedProcessRunner.run(
            executable: URL(fileURLWithPath: "/usr/bin/yes"),
            arguments: ["overflow"],
            timeout: 5,
            maxStdoutBytes: 4_096
        )
    }
    let elapsed = started.duration(to: clock.now)
    #expect(error == .outputTooLarge)
    #expect(elapsed < .seconds(1))
}

@Test("Running-process verifier rejects a non-Maple PID")
func runningVerifierRejectsOtherProcess() {
    #expect(!RunningProcessVerifier.isValidMapleAgent(pid: ProcessInfo.processInfo.processIdentifier))
}

@Test("Post-launch verification failure stops the child")
func postLaunchVerificationFailure() async {
    let clock = ContinuousClock()
    let started = clock.now
    let error = await capturedError {
        try await BoundedProcessRunner.run(
            executable: URL(fileURLWithPath: "/bin/sleep"),
            arguments: ["5"],
            timeout: 5,
            maxStdoutBytes: 1_024,
            postLaunchCheck: { @Sendable _ in false }
        )
    }
    #expect(error == .signatureInvalid)
    #expect(started.duration(to: clock.now) < .seconds(1))
}

@Test("Timeout force-kills a child that ignores SIGTERM and SIGINT")
func processForceKillsSignalIgnoringChild() async {
    let script = #"$SIG{TERM} = "IGNORE"; $SIG{INT} = "IGNORE"; sleep 20;"#
    let error = await capturedError {
        try await BoundedProcessRunner.run(
            executable: URL(fileURLWithPath: "/usr/bin/perl"),
            arguments: ["-e", script],
            timeout: 0.2,
            maxStdoutBytes: 1_024
        )
    }
    #expect(error == .timedOut)
}

@Test("Process runner maps a non-zero exit and never exposes stderr")
func processNonZeroExit() async {
    let error = await capturedError {
        try await BoundedProcessRunner.run(
            executable: URL(fileURLWithPath: "/usr/bin/false"),
            arguments: [],
            timeout: 2,
            maxStdoutBytes: 1024
        )
    }
    #expect(error == .commandFailed(exitCode: 1))
    #expect(error?.message.contains("false") == false)
}

@Test("Process runner times out a hanging child")
func processTimeout() async {
    let error = await capturedError {
        try await BoundedProcessRunner.run(
            executable: URL(fileURLWithPath: "/bin/sleep"),
            arguments: ["5"],
            timeout: 0.2,
            maxStdoutBytes: 1024
        )
    }
    #expect(error == .timedOut)
}

@Test("Installed Maple Agent is found at the fixed app-bundle path")
func locatesInstalledMapleBinary() throws {
    guard let url = MapleCLI.installedURL() else { return }
    #expect(url.path.hasSuffix("/Maple Agent.app/Contents/MacOS/maple-agent"))
}

@Test("CLI locator rejects a directory at an executable path")
func locatorRejectsDirectory() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("mwu-locator-\(UUID().uuidString)", isDirectory: true)
    let directory = root.appendingPathComponent("maple-agent", isDirectory: true)
    let script = root.appendingPathComponent("real-agent")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: script)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

    #expect(!MapleCLI.isRunnableFile(directory))
    #expect(MapleCLI.isRunnableFile(script))
}

@Test("codesign verifier rejects non-Maple binaries")
func verifierRejectsNonMapleBinary() async {
    #expect(!(await CodeSignatureVerifier.isValidMapleAgent(at: URL(fileURLWithPath: "/bin/ls"))))
    #expect(!(await CodeSignatureVerifier.isValidMapleAgent(at: URL(fileURLWithPath: "/usr/bin/true"))))
}

@Test("codesign verifier accepts the installed Maple Agent binary")
func verifierAcceptsInstalledMapleBinary() async {
    guard let url = MapleCLI.installedURL() else { return }
    #expect(await CodeSignatureVerifier.isValidMapleAgent(at: url))
}

@Test("CLI locator falls back to the home Applications copy")
func locatorUsesFixedPaths() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("mwu-cli-test-\(UUID().uuidString)", isDirectory: true)
    let binary = root.appendingPathComponent("Applications/Maple Agent.app/Contents/MacOS/maple-agent")
    try FileManager.default.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try Data("#!/bin/sh\nexit 0\n".utf8).write(to: binary)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)

    let real = "/Applications/Maple Agent.app/Contents/MacOS/maple-agent"
    let expected = FileManager.default.isExecutableFile(atPath: real) ? real : binary.path
    #expect(MapleCLI.installedURL(fileManager: .default, home: root)?.path == expected)
}
