import Foundation

public enum UsageFormatting {
    public static func percent(_ value: Double, locale: Locale = Locale(identifier: "en_US_POSIX")) -> String {
        let clamped = clampedPercent(value)
        return String(format: "%.1f%%", locale: locale, clamped)
    }

    public static func menuBarTitle(for snapshot: UsageSnapshot) -> String {
        let rounded = Int(clampedPercent(snapshot.usedPercent).rounded())
        return "\(rounded)%"
    }

    public static func usedFraction(_ snapshot: UsageSnapshot) -> Double {
        clampedPercent(snapshot.usedPercent) / 100
    }

    public static func amount(_ value: Double, locale: Locale = .current) -> String {
        value.formatted(
            .number
                .locale(locale)
                .grouping(.automatic)
                .precision(.fractionLength(0...1))
        )
    }

    public static func balanceDetail(
        amount: Double?,
        unit: String?,
        locale: Locale = .current
    ) -> String? {
        guard let amount, amount.isFinite, amount >= 0 else { return nil }
        let unit = unit?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let number = self.amount(amount, locale: locale)
        return unit.isEmpty ? number : "\(number) \(unit)"
    }

    /// Compact countdown: days + hours when at least a day remains, hours +
    /// minutes under a day, minutes under an hour.
    public static func countdown(to resetsAt: Date, now: Date) -> String {
        let seconds = resetsAt.timeIntervalSince(now)
        guard seconds.isFinite, seconds > 0 else { return "Resetting now" }

        let totalMinutes = Int(seconds / 60)
        guard totalMinutes >= 1 else { return "<1m" }

        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }

    public static func resetDate(
        _ resetsAt: Date,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened)
        style.locale = locale
        style.timeZone = timeZone
        style.calendar = Calendar(identifier: .gregorian)
        return resetsAt.formatted(style)
    }

    public static func updatedText(
        lastAttempt: Date?,
        now: Date,
        timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> String {
        guard let lastAttempt else { return "Not updated yet" }
        let elapsed = now.timeIntervalSince(lastAttempt)
        if elapsed >= 0, elapsed < 60 {
            return "Updated just now"
        }
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.locale = locale
        style.timeZone = timeZone
        style.calendar = Calendar(identifier: .gregorian)
        return "Updated \(lastAttempt.formatted(style))"
    }

    private static func clampedPercent(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 100)
    }
}
