import Foundation
import Testing
@testable import MapleWorkUsageKit

private let baseJSON = """
{
  "account": {"id": "acct_private", "email": "private@example.com"},
  "plan": {
    "name": "Max",
    "product_name": "Max",
    "key": "max",
    "is_subscribed": true,
    "payment_provider": "stripe"
  },
  "observed_at": "2027-01-01T09:39:44Z",
  "windows": [
    {
      "id": "monthly",
      "label": "Monthly",
      "short_label": "mo",
      "used_pct": 38.17,
      "remaining_pct": 61.83,
      "period_start": "2026-12-19T07:50:58Z",
      "resets_at": "2027-01-19T07:50:58Z",
      "duration_seconds": 2678400
    }
  ],
  "balances": [
    {
      "id": "plan_credits",
      "label": "Plan credits",
      "used": 76338,
      "remaining": 123662,
      "limit": 200000,
      "unit": "credits",
      "resets_at": "2027-01-19T07:50:58Z"
    }
  ],
  "can_chat": true
}
"""

private func date(_ raw: String) throws -> Date {
    try Date(raw, strategy: Date.ISO8601FormatStyle())
}

private func secondsBetween(_ observed: String, _ reset: String) throws -> TimeInterval {
    try date(reset).timeIntervalSince(try date(observed))
}

private func parseError(_ data: Data) -> UsageError? {
    do {
        _ = try UsageParser.parse(data)
        return nil
    } catch let error as UsageError {
        return error
    } catch {
        return .unavailable
    }
}

@Test("Parses the documented usage response and drops account fields")
func parsesDocumentedResponse() throws {
    let snapshot = try UsageParser.parse(Data(baseJSON.utf8))

    #expect(snapshot.planName == "Max")
    #expect(snapshot.windowLabel == "Monthly")
    #expect(snapshot.usedPercent == 38.17)
    #expect(snapshot.remainingPercent == 61.83)
    #expect(snapshot.usedAmount == 76_338)
    #expect(snapshot.remainingAmount == 123_662)
    #expect(snapshot.unit == "credits")
    #expect(snapshot.secondsUntilReset == (try secondsBetween("2027-01-01T09:39:44Z", "2027-01-19T07:50:58Z")))
}

@Test("Selects the monthly window and plan credits regardless of array order")
func selectsPrimaryRecords() throws {
    let json = """
    {
      "observed_at": "2027-01-01T09:39:44Z",
      "plan": {"name": "Plus"},
      "windows": [
        {"id": "weekly", "label": "Weekly", "used_pct": 77, "remaining_pct": 23, "resets_at": "2027-01-05T00:00:00Z"},
        {"id": "monthly", "label": "Monthly", "used_pct": 12, "remaining_pct": 88, "resets_at": "2027-01-19T00:00:00Z"}
      ],
      "balances": [
        {"id": "bonus", "used": 1, "remaining": 9, "limit": 10, "unit": "bonus", "resets_at": "2027-01-02T00:00:00Z"},
        {"id": "plan_credits", "used": 88, "remaining": 12, "limit": 100, "unit": "credits", "resets_at": "2027-01-19T00:00:00Z"}
      ]
    }
    """
    let snapshot = try UsageParser.parse(Data(json.utf8))
    #expect(snapshot.windowLabel == "Monthly")
    #expect(snapshot.usedPercent == 12)
    #expect(snapshot.remainingPercent == 88)
    #expect(snapshot.usedAmount == 88)
    #expect(snapshot.remainingAmount == 12)
    #expect(snapshot.unit == "credits")
    #expect(snapshot.secondsUntilReset == (try secondsBetween("2027-01-01T09:39:44Z", "2027-01-19T00:00:00Z")))
}

@Test("Derives percentages from balance when window percentages are absent")
func derivesPercentagesFromBalance() throws {
    let json = """
    {
      "observed_at": "2027-01-01T09:39:44Z",
      "windows": [{"id": "monthly", "label": "Monthly", "resets_at": "2027-01-19T07:50:58Z"}],
      "balances": [{"id": "plan_credits", "used": 50, "remaining": 50, "limit": 100, "unit": "credits"}]
    }
    """
    let snapshot = try UsageParser.parse(Data(json.utf8))
    #expect(snapshot.usedPercent == 50)
    #expect(snapshot.remainingPercent == 50)
    #expect(snapshot.planName == nil)
}

@Test("Falls back to a balance-only response")
func balanceOnlyResponse() throws {
    let json = """
    {
      "observed_at": "2027-01-01T09:39:44.123Z",
      "plan": {"product_name": "Starter"},
      "balances": [
        {"id": "plan_credits", "used": 25, "remaining": 75, "limit": 100, "unit": "credits", "resets_at": "2027-01-05T00:00:00Z"}
      ]
    }
    """
    let snapshot = try UsageParser.parse(Data(json.utf8))
    #expect(snapshot.planName == "Starter")
    #expect(snapshot.windowLabel == "Current period")
    #expect(snapshot.usedPercent == 25)
    #expect(snapshot.remainingPercent == 75)
    #expect(snapshot.secondsUntilReset == (try secondsBetween("2027-01-01T09:39:44.123Z", "2027-01-05T00:00:00Z")))
}

@Test("Clamps out-of-range percentages")
func clampsPercentages() throws {
    let json = """
    {
      "observed_at": "2027-01-01T09:39:44Z",
      "windows": [{"id": "monthly", "used_pct": 140.5, "remaining_pct": -3, "resets_at": "2027-01-19T07:50:58Z"}]
    }
    """
    let snapshot = try UsageParser.parse(Data(json.utf8))
    #expect(snapshot.usedPercent == 100)
    #expect(snapshot.remainingPercent == 0)
}

@Test("Strips control characters and bounds untrusted display strings")
func sanitizesLabels() throws {
    let longPlan = "Max\\nPlan" + String(repeating: "x", count: 100)
    let json = """
    {
      "observed_at": "2027-01-01T09:39:44Z",
      "plan": {"name": "\(longPlan)"},
      "windows": [{"id": "monthly", "label": "Month\\u0000ly\\nPlan", "used_pct": 1, "remaining_pct": 99, "resets_at": "2027-01-19T07:50:58Z"}],
      "balances": [{"id": "plan_credits", "used": 1, "remaining": 99, "limit": 100, "unit": "credits\\n\(String(repeating: "u", count: 40))"}]
    }
    """
    let snapshot = try UsageParser.parse(Data(json.utf8))
    let planName = try #require(snapshot.planName)
    let windowLabel = snapshot.windowLabel
    let unit = try #require(snapshot.unit)

    #expect(planName.count == 24)
    #expect(!planName.contains("\n"))
    #expect(windowLabel == "MonthlyPlan")
    #expect(unit.count == 16)
    #expect(!unit.contains("\n"))
}

@Test("Rejects malformed, incomplete, and oversized payloads")
func rejectsBadPayloads() {
    #expect(parseError(Data("not json".utf8)) == .invalidResponse)
    #expect(parseError(Data("{}".utf8)) == .invalidResponse)

    let noReset = """
    {"observed_at":"2027-01-01T09:39:44Z","windows":[{"id":"monthly","used_pct":10,"remaining_pct":90}]}
    """
    #expect(parseError(Data(noReset.utf8)) == .invalidResponse)

    let noObserved = """
    {"windows":[{"id":"monthly","used_pct":10,"remaining_pct":90,"resets_at":"2027-01-19T07:50:58Z"}]}
    """
    #expect(parseError(Data(noObserved.utf8)) == .invalidResponse)

    let emptyCollections = """
    {"observed_at":"2027-01-01T09:39:44Z","windows":[],"balances":[]}
    """
    #expect(parseError(Data(emptyCollections.utf8)) == .invalidResponse)

    let noPercentages = """
    {"observed_at":"2027-01-01T09:39:44Z","windows":[{"id":"monthly","resets_at":"2027-01-19T07:50:58Z"}]}
    """
    #expect(parseError(Data(noPercentages.utf8)) == .invalidResponse)

    let oversized = Data(repeating: 0x20, count: UsageParser.maximumPayloadBytes + 1)
    #expect(parseError(oversized) == .invalidResponse)
    #expect(parseError(Data()) == .invalidResponse)
}

@Test("Time parsing accepts whole seconds and fractional seconds")
func acceptsBothISO8601Forms() throws {
    let json = """
    {
      "observed_at": "2027-01-01T09:39:44.500Z",
      "windows": [{"id": "monthly", "used_pct": 10, "remaining_pct": 90, "resets_at": "2027-01-19T07:50:58.25Z"}]
    }
    """
    let snapshot = try UsageParser.parse(Data(json.utf8))
    #expect(snapshot.secondsUntilReset == (try secondsBetween("2027-01-01T09:39:44.500Z", "2027-01-19T07:50:58.25Z")))
}

@Test("Derives the missing percentage from whichever side is present")
func derivesOneSidedPercentage() throws {
    let usedOnly = """
    {"observed_at":"2027-01-01T09:39:44Z","windows":[{"id":"monthly","used_pct":25,"resets_at":"2027-01-19T07:50:58Z"}]}
    """
    let fromUsed = try UsageParser.parse(Data(usedOnly.utf8))
    #expect(fromUsed.usedPercent == 25)
    #expect(fromUsed.remainingPercent == 75)

    let remainingOnly = """
    {"observed_at":"2027-01-01T09:39:44Z","windows":[{"id":"monthly","remaining_pct":80,"resets_at":"2027-01-19T07:50:58Z"}]}
    """
    let fromRemaining = try UsageParser.parse(Data(remainingOnly.utf8))
    #expect(fromRemaining.usedPercent == 20)
    #expect(fromRemaining.remainingPercent == 80)
}

@Test("Countdown uses server remaining time, not the Mac clock")
func countdownIgnoresLocalClockSkew() throws {
    let snapshot = try UsageParser.parse(Data(baseJSON.utf8))
    let skewedLocalNow = Date(timeIntervalSince1970: 0)
    let localReset = skewedLocalNow.addingTimeInterval(snapshot.secondsUntilReset)
    #expect(UsageFormatting.countdown(to: localReset, now: skewedLocalNow) == "17d 22h")
}
