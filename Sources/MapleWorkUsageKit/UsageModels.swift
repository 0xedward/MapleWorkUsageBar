import Foundation

/// The small, allowlisted slice of a Maple usage response that the app displays.
/// Account identity and every other response field are intentionally absent.
public struct UsageSnapshot: Equatable, Sendable {
    public let planName: String?
    public let windowLabel: String
    public let usedPercent: Double
    public let remainingPercent: Double
    public let usedAmount: Double?
    public let remainingAmount: Double?
    public let unit: String?
    public let secondsUntilReset: TimeInterval

    public init(
        planName: String?,
        windowLabel: String,
        usedPercent: Double,
        remainingPercent: Double,
        usedAmount: Double?,
        remainingAmount: Double?,
        unit: String?,
        secondsUntilReset: TimeInterval
    ) {
        self.planName = planName
        self.windowLabel = windowLabel
        self.usedPercent = usedPercent
        self.remainingPercent = remainingPercent
        self.usedAmount = usedAmount
        self.remainingAmount = remainingAmount
        self.unit = unit
        self.secondsUntilReset = secondsUntilReset
    }

    /// Deterministic sample used only by snapshot rendering and tests.
    public static func sample(now: Date) -> UsageSnapshot {
        UsageSnapshot(
            planName: "Max",
            windowLabel: "Monthly",
            usedPercent: 38.17,
            remainingPercent: 61.83,
            usedAmount: 76_338,
            remainingAmount: 123_662,
            unit: "credits",
            secondsUntilReset: 17 * 86_400 + 22 * 3_600 + 15 * 60
        )
    }
}

public enum UsageState: Equatable, Sendable {
    case loading
    case loaded(UsageSnapshot)
    case failed(UsageError)
}

public enum UsageError: Error, Equatable, Sendable {
    case cliNotInstalled
    case signatureInvalid
    case launchFailed
    case commandFailed(exitCode: Int32)
    case timedOut
    case outputTooLarge
    case invalidResponse
    case unavailable

    public var title: String {
        "Usage unavailable"
    }

    /// Deliberately generic: no stderr, account data, or filesystem paths.
    public var message: String {
        switch self {
        case .cliNotInstalled:
            "Maple Agent isn’t installed in Applications."
        case .signatureInvalid:
            "The Maple Agent app couldn’t be verified."
        case .launchFailed:
            "Maple Agent couldn’t be opened."
        case .commandFailed:
            "Maple Agent couldn’t read your usage. Check that you’re signed in, then try again."
        case .timedOut:
            "Maple Agent took too long to answer. Try again."
        case .outputTooLarge:
            "Maple Agent returned more data than expected."
        case .invalidResponse:
            "Maple Agent returned usage in an unexpected format."
        case .unavailable:
            "Usage couldn’t be read right now."
        }
    }
}
