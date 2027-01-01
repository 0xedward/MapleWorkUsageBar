import Foundation
import Testing
@testable import MapleWorkUsageKit

private let base = Date(timeIntervalSince1970: 1_800_000_000)

@Test("Percent formatting is fixed to one decimal and clamped")
func percentFormatting() {
    #expect(UsageFormatting.percent(38.17) == "38.2%")
    #expect(UsageFormatting.percent(61.83) == "61.8%")
    #expect(UsageFormatting.percent(100) == "100.0%")
    #expect(UsageFormatting.percent(-5) == "0.0%")
    #expect(UsageFormatting.percent(150) == "100.0%")
    #expect(UsageFormatting.percent(.nan) == "0.0%")
}

@Test("Menu bar title uses a compact whole percentage")
func menuBarTitle() {
    let sample = UsageSnapshot.sample(now: base)
    #expect(UsageFormatting.menuBarTitle(for: sample) == "38%")

    let near = UsageSnapshot(
        planName: nil, windowLabel: "Monthly", usedPercent: 99.6, remainingPercent: 0.4,
        usedAmount: nil, remainingAmount: nil, unit: nil, secondsUntilReset: 0
    )
    #expect(UsageFormatting.menuBarTitle(for: near) == "100%")
    #expect(abs(UsageFormatting.usedFraction(sample) - 0.3817) < 0.000_001)
    #expect(abs(UsageFormatting.usedFraction(near) - 0.996) < 0.000_001)
}

@Test("Credit formatting groups digits and tolerates a missing unit")
func creditFormatting() {
    let us = Locale(identifier: "en_US")
    #expect(UsageFormatting.amount(76_338, locale: us) == "76,338")
    #expect(UsageFormatting.balanceDetail(amount: 76_338, unit: "credits", locale: us) == "76,338 credits")
    #expect(UsageFormatting.balanceDetail(amount: 1_234.5, unit: "", locale: us) == "1,234.5")
    #expect(UsageFormatting.balanceDetail(amount: nil, unit: "credits", locale: us) == nil)
    #expect(UsageFormatting.balanceDetail(amount: -1, unit: "credits", locale: us) == nil)
}

@Test("Countdown picks days and hours, hours and minutes, or minutes")
func countdown() {
    let cases: [(seconds: Double, expected: String)] = [
        (0, "Resetting now"),
        (-10, "Resetting now"),
        (30, "<1m"),
        (3_540, "59m"),
        (3_600, "1h 0m"),
        (86_340, "23h 59m"),
        (86_400, "1d 0h"),
        (1_548_900, "17d 22h"),
    ]
    for testCase in cases {
        let reset = base.addingTimeInterval(testCase.seconds)
        #expect(UsageFormatting.countdown(to: reset, now: base) == testCase.expected)
    }
}

@Test("Reset date is formatted in the supplied zone and locale")
func resetDateFormatting() {
    let reset = try! Date("2027-01-19T07:50:58Z", strategy: .iso8601)
    let formatted = UsageFormatting.resetDate(
        reset,
        timeZone: TimeZone(secondsFromGMT: 0)!,
        locale: Locale(identifier: "en_US")
    )
    #expect(formatted.contains("Jan 19, 2027"))
    #expect(formatted.contains("7:50"))
}

@Test("Updated text handles never, just now, and an older timestamp")
func updatedText() {
    #expect(UsageFormatting.updatedText(lastAttempt: nil, now: base) == "Not updated yet")
    #expect(UsageFormatting.updatedText(lastAttempt: base.addingTimeInterval(-10), now: base) == "Updated just now")
    #expect(UsageFormatting.updatedText(lastAttempt: base.addingTimeInterval(120), now: base) != "Updated just now")

    let old = UsageFormatting.updatedText(
        lastAttempt: base.addingTimeInterval(-180),
        now: base,
        timeZone: TimeZone(secondsFromGMT: 0)!,
        locale: Locale(identifier: "en_US")
    )
    #expect(old.hasPrefix("Updated "))
    #expect(!old.contains("just now"))
}
