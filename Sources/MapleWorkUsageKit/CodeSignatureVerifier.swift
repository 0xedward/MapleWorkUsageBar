import Foundation

/// Verifies Maple's Team ID with Apple's signed `codesign` tool. This keeps the
/// app source Swift-only; `codesign` and Security remain native Apple code.
public enum CodeSignatureVerifier {
    static let requirement = """
    identifier "cloud.opensecret.maple.agent" and anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "X773Y823TN"
    """

    private static let codesignURL = URL(fileURLWithPath: "/usr/bin/codesign")

    public static func isValidMapleAgent(at url: URL) async -> Bool {
        do {
            _ = try await BoundedProcessRunner.run(
                executable: codesignURL,
                arguments: [
                    "--verify",
                    "--strict",
                    "--verbose=0",
                    "-R=\(requirement)",
                    url.path,
                ],
                timeout: 5,
                maxStdoutBytes: 16 * 1024
            )
            return true
        } catch {
            return false
        }
    }
}
