import Foundation

public enum RefreshInterval: Int, CaseIterable, Identifiable, Sendable {
    case oneMinute = 60
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case thirtyMinutes = 1800
    case oneHour = 3600
    case manual = 0

    public static let storageKey = "refreshIntervalSeconds"
    public static let defaultValue: RefreshInterval = .fiveMinutes

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .oneMinute: "Every minute"
        case .fiveMinutes: "Every 5 minutes"
        case .fifteenMinutes: "Every 15 minutes"
        case .thirtyMinutes: "Every 30 minutes"
        case .oneHour: "Every hour"
        case .manual: "Manual only"
        }
    }

    public var pollDuration: Duration? {
        self == .manual ? nil : .seconds(rawValue)
    }

    public static func stored(in defaults: UserDefaults = .standard) -> RefreshInterval {
        guard let raw = defaults.object(forKey: storageKey) as? Int,
              let interval = RefreshInterval(rawValue: raw)
        else {
            return defaultValue
        }
        return interval
    }
}
