import Foundation
import Security

/// Security C interop is confined to this file. It passes integers and
/// Swift-managed references; it performs no pointer operations.
enum RunningProcessVerifier {
    static func isValidMapleAgent(pid: Int32) -> Bool {
        let attributes: [CFString: Any] = [kSecGuestAttributePid: NSNumber(value: pid)]
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(
            nil,
            attributes as CFDictionary,
            [],
            &code
        ) == errSecSuccess,
            let code,
            let requirement = requirement()
        else {
            return false
        }

        let flags = SecCSFlags(rawValue: UInt32(kSecCSStrictValidate))
        return SecCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    private static func requirement() -> SecRequirement? {
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(
            CodeSignatureVerifier.requirement as CFString,
            [],
            &requirement
        ) == errSecSuccess else {
            return nil
        }
        return requirement
    }
}
