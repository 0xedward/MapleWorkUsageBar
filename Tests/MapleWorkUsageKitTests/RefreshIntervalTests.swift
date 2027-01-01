import Foundation
import Testing
@testable import MapleWorkUsageKit

@Test("Stored refresh interval defaults to five minutes and rejects invalid values")
func storedRefreshInterval() throws {
    let suite = "mwu.refresh-interval.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    #expect(RefreshInterval.stored(in: defaults) == .fiveMinutes)

    defaults.set(RefreshInterval.fifteenMinutes.rawValue, forKey: RefreshInterval.storageKey)
    #expect(RefreshInterval.stored(in: defaults) == .fifteenMinutes)

    defaults.set(-1, forKey: RefreshInterval.storageKey)
    #expect(RefreshInterval.stored(in: defaults) == .fiveMinutes)
}

@Test("Refresh intervals map to poll durations and Manual has none")
func refreshIntervalDurations() {
    #expect(RefreshInterval.oneMinute.pollDuration == .seconds(60))
    #expect(RefreshInterval.fiveMinutes.pollDuration == .seconds(300))
    #expect(RefreshInterval.fifteenMinutes.pollDuration == .seconds(900))
    #expect(RefreshInterval.thirtyMinutes.pollDuration == .seconds(1800))
    #expect(RefreshInterval.oneHour.pollDuration == .seconds(3600))
    #expect(RefreshInterval.manual.pollDuration == nil)
    #expect(RefreshInterval.manual.title == "Manual only")
}
