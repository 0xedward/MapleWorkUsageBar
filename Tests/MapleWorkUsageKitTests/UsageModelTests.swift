import Foundation
import os
import Testing
@testable import MapleWorkUsageKit

private actor RecordingProvider: UsageProviding {
    private var result: Result<UsageSnapshot, UsageError>
    private var calls = 0

    init(_ result: Result<UsageSnapshot, UsageError>) {
        self.result = result
    }

    func fetchUsage() async throws -> UsageSnapshot {
        calls += 1
        return try result.get()
    }

    func callCount() -> Int {
        calls
    }
}

@MainActor
private func waitUntilIdle(_ model: UsageModel, expectedCalls: Int, provider: RecordingProvider) async {
    for _ in 0..<300 {
        if !model.isRefreshing, await provider.callCount() == expectedCalls {
            return
        }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
private func waitUntilIdle(_ model: UsageModel, expectedCalls: Int, provider: SequenceProvider) async {
    for _ in 0..<300 {
        if !model.isRefreshing, await provider.callCount() == expectedCalls {
            return
        }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

@MainActor
@Test("Refresh loads a snapshot and publishes the result")
func refreshLoadsSnapshot() async {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let snapshot = UsageSnapshot.sample(now: now)
    let provider = RecordingProvider(.success(snapshot))
    let model = UsageModel(provider: provider, fixedNow: now)

    var changes = 0
    model.onChange = { changes += 1 }

    model.refresh(force: true)
    await waitUntilIdle(model, expectedCalls: 1, provider: provider)

    #expect(model.state == .loaded(snapshot))
    #expect(model.lastAttempt == now)
    #expect(!model.isRefreshing)
    #expect(changes == 1)
}

@MainActor
@Test("Refresh errors become a plain generic error state")
func refreshErrorIsMapped() async {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let provider = RecordingProvider(.failure(.commandFailed(exitCode: 1)))
    let model = UsageModel(provider: provider, fixedNow: now)

    model.refresh(force: true)
    await waitUntilIdle(model, expectedCalls: 1, provider: provider)

    #expect(model.state == .failed(.commandFailed(exitCode: 1)))
    #expect(!model.isRefreshing)

    if case .failed(let error) = model.state {
        #expect(error.message == "Maple Agent couldn’t read your usage. Check that you’re signed in, then try again.")
        #expect(!error.message.contains("/Applications"))
        #expect(!error.message.contains("usage --json"))
    }
}

@MainActor
@Test("Refresh coalesces and throttles, then allows a forced retry")
func refreshThrottling() async {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let snapshot = UsageSnapshot.sample(now: now)
    let provider = RecordingProvider(.success(snapshot))
    let clock = OSAllocatedUnfairLock(initialState: now)
    let model = UsageModel(provider: provider, clock: { clock.withLock { $0 } })

    model.refresh(force: true)
    await waitUntilIdle(model, expectedCalls: 1, provider: provider)

    model.refresh()
    #expect(await provider.callCount() == 1)

    clock.withLock { $0 = now.addingTimeInterval(UsageModel.minimumRefreshInterval + 1) }
    model.refresh()
    await waitUntilIdle(model, expectedCalls: 2, provider: provider)
    #expect(await provider.callCount() == 2)
    #expect(model.lastAttempt == now.addingTimeInterval(UsageModel.minimumRefreshInterval + 1))

    model.refresh(force: true)
    await waitUntilIdle(model, expectedCalls: 3, provider: provider)
    #expect(await provider.callCount() == 3)
}

@MainActor
@Test("A failure after success replaces stale data with the failure state")
func failureReplacesStaleData() async {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let snapshot = UsageSnapshot.sample(now: now)
    let provider = ToggleProvider(snapshot: snapshot)
    let clock = OSAllocatedUnfairLock(initialState: now)
    let model = UsageModel(provider: provider, clock: { clock.withLock { $0 } })

    model.refresh(force: true)
    for _ in 0..<100 where model.isRefreshing { try? await Task.sleep(for: .milliseconds(5)) }
    #expect(model.state == .loaded(snapshot))

    await provider.failNext()
    model.refresh(force: true)
    for _ in 0..<100 {
        if case .failed = model.state, !model.isRefreshing { break }
        try? await Task.sleep(for: .milliseconds(5))
    }
    #expect(model.state == .failed(.timedOut))
}

@MainActor
@Test("A failed refresh retries immediately and notifies while loading")
func retryAfterFailure() async {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let snapshot = UsageSnapshot.sample(now: now)
    let provider = SequenceProvider([.failure(.timedOut), .success(snapshot)])
    let model = UsageModel(provider: provider, fixedNow: now)

    model.refresh(force: true)
    await waitUntilIdle(model, expectedCalls: 1, provider: provider)
    #expect(model.state == .failed(.timedOut))

    var changes = 0
    model.onChange = { changes += 1 }
    model.refreshIfStale()
    await waitUntilIdle(model, expectedCalls: 2, provider: provider)

    #expect(model.state == .loaded(snapshot))
    #expect(changes == 2)
}

private actor SequenceProvider: UsageProviding {
    private var results: [Result<UsageSnapshot, UsageError>]
    private var calls = 0

    init(_ results: [Result<UsageSnapshot, UsageError>]) {
        self.results = results
    }

    func fetchUsage() async throws -> UsageSnapshot {
        let index = min(calls, results.count - 1)
        calls += 1
        return try results[index].get()
    }

    func callCount() -> Int {
        calls
    }
}

private actor ToggleProvider: UsageProviding {
    private let snapshot: UsageSnapshot
    private var shouldFail = false

    init(snapshot: UsageSnapshot) {
        self.snapshot = snapshot
    }

    func failNext() {
        shouldFail = true
    }

    func fetchUsage() async throws -> UsageSnapshot {
        if shouldFail { throw UsageError.timedOut }
        return snapshot
    }
}
