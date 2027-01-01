import Combine
import Foundation

@MainActor
public final class UsageModel: ObservableObject {
    public nonisolated static let minimumRefreshInterval: TimeInterval = 30

    @Published public private(set) var state: UsageState = .loading
    @Published public private(set) var isRefreshing = false
    @Published public private(set) var lastAttempt: Date?

    /// Snapshot/preview mode fixes the clock so rendered countdowns are stable.
    public let fixedNow: Date?
    public var onChange: (@MainActor () -> Void)?

    private let provider: any UsageProviding
    private let clock: @MainActor @Sendable () -> Date
    private var refreshTask: Task<Void, Never>?

    public init(
        provider: any UsageProviding = UsageClient.live,
        fixedNow: Date? = nil,
        clock: @escaping @MainActor @Sendable () -> Date = { Date() }
    ) {
        self.provider = provider
        self.fixedNow = fixedNow
        if let fixedNow {
            self.clock = { fixedNow }
        } else {
            self.clock = clock
        }
    }

    /// Builds a deterministic model for snapshot rendering without touching
    /// the network or the real Maple Agent binary.
    public init(previewState: UsageState, fixedNow: Date) {
        self.provider = UsageClient.live
        self.fixedNow = fixedNow
        self.clock = { fixedNow }
        self.state = previewState
        if case .loading = previewState {
            self.isRefreshing = true
        } else {
            self.lastAttempt = fixedNow
        }
    }

    /// Coalesces overlapping requests and throttles non-forced refresh.
    public func refresh(force: Bool = false) {
        guard refreshTask == nil else { return }

        let now = clock()
        let isRetryingAfterFailure: Bool
        if case .failed = state {
            isRetryingAfterFailure = true
        } else {
            isRetryingAfterFailure = false
        }
        if !force, !isRetryingAfterFailure, let lastAttempt,
           now.timeIntervalSince(lastAttempt) < Self.minimumRefreshInterval
        {
            return
        }

        if isRetryingAfterFailure {
            state = .loading
            onChange?()
        }
        isRefreshing = true

        let provider = self.provider
        refreshTask = Task { [weak self] in
            let result: Result<UsageSnapshot, UsageError>
            do {
                result = .success(try await provider.fetchUsage())
            } catch let error as UsageError {
                result = .failure(error)
            } catch {
                result = .failure(.unavailable)
            }

            guard !Task.isCancelled, let self else { return }
            self.finish(result)
        }
    }

    public func refreshIfStale() {
        refresh(force: false)
    }

    public func cancel() {
        refreshTask?.cancel()
        refreshTask = nil
        isRefreshing = false
    }

    private func finish(_ result: Result<UsageSnapshot, UsageError>) {
        let now = clock()
        lastAttempt = now
        refreshTask = nil
        isRefreshing = false

        switch result {
        case .success(let snapshot):
            state = .loaded(snapshot)
        case .failure(let error):
            state = .failed(error)
        }
        onChange?()
    }
}
