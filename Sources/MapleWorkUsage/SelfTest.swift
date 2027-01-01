#if DEBUG
import Foundation
import MapleWorkUsageKit

/// Runs the same core paths the app uses, including one real `usage --json`
/// query. It prints only percentages and countdowns, never account fields.
enum SelfTest {
    @MainActor
    static func run() async -> Int32 {
        var failures = 0

        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            let suffix = detail.isEmpty ? "" : " — \(detail)"
            print("\(condition ? "PASS" : "FAIL") \(name)\(suffix)")
            if !condition { failures += 1 }
        }

        let now = Date()
        let sample = UsageSnapshot.sample(now: now)
        check("used percentage format", UsageFormatting.percent(sample.usedPercent) == "38.2%")
        check("remaining percentage format", UsageFormatting.percent(sample.remainingPercent) == "61.8%")
        check("menu bar title", UsageFormatting.menuBarTitle(for: sample) == "38%")
        check("used balance format", UsageFormatting.balanceDetail(amount: sample.usedAmount, unit: sample.unit, locale: Locale(identifier: "en_US")) == "76,338 credits")
        let sampleReset = now.addingTimeInterval(sample.secondsUntilReset)
        check("countdown days and hours", UsageFormatting.countdown(to: sampleReset, now: now) == "17d 22h")

        let cliURL = MapleCLI.installedURL()
        check("official Maple Agent binary found", cliURL != nil)
        let rejectsOther = !(await CodeSignatureVerifier.isValidMapleAgent(at: URL(fileURLWithPath: "/bin/ls")))
        check("codesign rejects non-Maple binary", rejectsOther)
        if let cliURL {
            let verified = await CodeSignatureVerifier.isValidMapleAgent(at: cliURL)
            check("Maple Team ID verified", verified)
        }

        do {
            let snapshot = try await UsageClient.live.fetchUsage()
            check("live usage read", snapshot.usedPercent >= 0 && snapshot.usedPercent <= 100)
            check("live reset is in the future", snapshot.secondsUntilReset > 0)
            let used = UsageFormatting.percent(snapshot.usedPercent)
            let left = UsageFormatting.percent(snapshot.remainingPercent)
            let reset = UsageFormatting.countdown(to: Date().addingTimeInterval(snapshot.secondsUntilReset), now: Date())
            print("LIVE used=\(used) left=\(left) resets=\(reset)")
        } catch {
            check("live usage read", false, "\(error)")
        }

        let model = UsageModel(provider: StaticUsageProvider(snapshot: sample), fixedNow: now)
        model.refresh(force: true)
        for _ in 0..<100 where model.isRefreshing {
            try? await Task.sleep(for: .milliseconds(10))
        }
        if case .loaded(let loaded) = model.state {
            check("usage model smoke", loaded == sample)
        } else {
            check("usage model smoke", false)
        }

        print(failures == 0 ? "SELFTEST PASS" : "SELFTEST FAIL (\(failures))")
        return failures == 0 ? 0 : 1
    }
}

private struct StaticUsageProvider: UsageProviding {
    let snapshot: UsageSnapshot

    func fetchUsage() async throws -> UsageSnapshot {
        snapshot
    }
}
#endif
