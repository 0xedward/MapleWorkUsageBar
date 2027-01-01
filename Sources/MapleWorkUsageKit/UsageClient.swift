import Foundation

public protocol UsageProviding: Sendable {
    func fetchUsage() async throws -> UsageSnapshot
}

/// The only production data source: the official `maple-agent usage --json`
/// command. This query reports plan usage and does not run a model turn.
public struct UsageClient: UsageProviding {
    public static let live = UsageClient()

    private static let timeout: TimeInterval = 10
    private static let maxOutputBytes = 128 * 1024

    public func fetchUsage() async throws -> UsageSnapshot {
        guard let executable = MapleCLI.installedURL() else {
            throw UsageError.cliNotInstalled
        }
        guard await CodeSignatureVerifier.isValidMapleAgent(at: executable) else {
            throw UsageError.signatureInvalid
        }

        let postLaunchCheck: @Sendable (Int32) -> Bool = { pid in
            RunningProcessVerifier.isValidMapleAgent(pid: pid)
        }

        let data: Data
        do {
            data = try await BoundedProcessRunner.run(
                executable: executable,
                arguments: ["usage", "--json"],
                timeout: Self.timeout,
                maxStdoutBytes: Self.maxOutputBytes,
                postLaunchCheck: postLaunchCheck
            )
        } catch let error as UsageError {
            throw error
        } catch {
            throw UsageError.unavailable
        }

        return try UsageParser.parse(data)
    }
}
