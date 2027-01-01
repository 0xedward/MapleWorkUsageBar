import Foundation

/// Parses only the fields needed for display. Everything else in the payload,
/// including account identity, is ignored by `Decodable`.
public enum UsageParser {
    public static let maximumPayloadBytes = 256 * 1024

    public static func parse(_ data: Data) throws -> UsageSnapshot {
        guard data.count <= maximumPayloadBytes, !data.isEmpty else {
            throw UsageError.invalidResponse
        }

        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: data)
        } catch {
            throw UsageError.invalidResponse
        }

        guard let observedAt = parseDate(payload.observedAt) else {
            throw UsageError.invalidResponse
        }

        let window = primaryWindow(from: payload.windows)
        let balance = primaryBalance(from: payload.balances)
        guard window != nil || balance != nil else {
            throw UsageError.invalidResponse
        }

        guard let resetsAt = parseDate(window?.resetsAt) ?? parseDate(balance?.resetsAt) else {
            throw UsageError.invalidResponse
        }

        let usedAmount = validAmount(balance?.used)
        let remainingAmount = validAmount(balance?.remaining)
        let limitAmount = validAmount(balance?.limit)

        let derivedUsed = derivedPercent(used: usedAmount, limit: limitAmount)
        let windowUsed = validFinite(window?.usedPct)
        let windowRemaining = validFinite(window?.remainingPct)
        let candidateUsed = windowUsed ?? derivedUsed ?? windowRemaining.map { 100 - $0 }
        let candidateRemaining = windowRemaining
            ?? derivedUsed.map { 100 - $0 }
            ?? candidateUsed.map { 100 - $0 }

        guard let usedRaw = candidateUsed, let remainingRaw = candidateRemaining else {
            throw UsageError.invalidResponse
        }

        let windowLabel = cleanText(window?.label, maximumLength: 24)
            ?? cleanText(window?.id, maximumLength: 24)?.capitalized
            ?? "Current period"

        let planName = cleanText(payload.plan?.name, maximumLength: 24)
            ?? cleanText(payload.plan?.productName, maximumLength: 24)

        let unit: String?
        if balance != nil {
            unit = cleanText(balance?.unit, maximumLength: 16) ?? "credits"
        } else {
            unit = nil
        }

        return UsageSnapshot(
            planName: planName,
            windowLabel: windowLabel,
            usedPercent: clampPercent(usedRaw),
            remainingPercent: clampPercent(remainingRaw),
            usedAmount: usedAmount,
            remainingAmount: remainingAmount,
            unit: unit,
            secondsUntilReset: resetsAt.timeIntervalSince(observedAt)
        )
    }

    private static func primaryWindow(from windows: [WindowDTO]?) -> WindowDTO? {
        guard let windows, !windows.isEmpty else { return nil }
        return windows.first { $0.id?.lowercased() == "monthly" } ?? windows.first
    }

    private static func primaryBalance(from balances: [BalanceDTO]?) -> BalanceDTO? {
        guard let balances, !balances.isEmpty else { return nil }
        if let planCredits = balances.first(where: { $0.id?.lowercased() == "plan_credits" }) {
            return planCredits
        }
        if let limited = balances.first(where: { (validAmount($0.limit) ?? 0) > 0 }) {
            return limited
        }
        return balances.first
    }

    private static func parseDate(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, raw.count <= 64
        else {
            return nil
        }

        let plain = Date.ISO8601FormatStyle(includingFractionalSeconds: false)
        if let date = try? plain.parse(raw) { return date }

        let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return try? fractional.parse(raw)
    }

    private static func validFinite(_ value: Double?) -> Double? {
        guard let value, value.isFinite else { return nil }
        return value
    }

    private static func validAmount(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value >= 0, value <= 1_000_000_000_000_000 else {
            return nil
        }
        return value
    }

    private static func derivedPercent(used: Double?, limit: Double?) -> Double? {
        guard let used, let limit, limit > 0 else { return nil }
        let percent = used / limit * 100
        return percent.isFinite ? percent : nil
    }

    private static func clampPercent(_ value: Double) -> Double {
        min(max(value, 0), 100)
    }

    /// Display strings are untrusted text: strip control characters, trim,
    /// collapse length, and reject empty results.
    static func cleanText(_ raw: String?, maximumLength: Int) -> String? {
        guard let raw else { return nil }
        let filtered = raw.filter { character in
            !character.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        }
        let trimmed = filtered.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, maximumLength > 0 else { return nil }
        return String(trimmed.prefix(maximumLength))
    }

    private struct Payload: Decodable {
        let observedAt: String?
        let plan: PlanDTO?
        let windows: [WindowDTO]?
        let balances: [BalanceDTO]?

        enum CodingKeys: String, CodingKey {
            case observedAt = "observed_at"
            case plan
            case windows
            case balances
        }
    }

    private struct PlanDTO: Decodable {
        let name: String?
        let productName: String?

        enum CodingKeys: String, CodingKey {
            case name
            case productName = "product_name"
        }
    }

    private struct WindowDTO: Decodable {
        let id: String?
        let label: String?
        let usedPct: Double?
        let remainingPct: Double?
        let resetsAt: String?

        enum CodingKeys: String, CodingKey {
            case id
            case label
            case usedPct = "used_pct"
            case remainingPct = "remaining_pct"
            case resetsAt = "resets_at"
        }
    }

    private struct BalanceDTO: Decodable {
        let id: String?
        let used: Double?
        let remaining: Double?
        let limit: Double?
        let unit: String?
        let resetsAt: String?

        enum CodingKeys: String, CodingKey {
            case id
            case used
            case remaining
            case limit
            case unit
            case resetsAt = "resets_at"
        }
    }
}
