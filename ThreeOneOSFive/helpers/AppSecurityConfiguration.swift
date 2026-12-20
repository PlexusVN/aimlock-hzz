import Foundation

/// Production public configuration. Private signing/master keys stay on the server.
enum AppSecurityConfiguration {
    // Server authorization retains auth/data mode (no IPA seal or auto bans).
    // Independent local gates protect every API request and patch commit.
    static let authAndDataProtectionOnly = true
    static let localIntegrityEnforced = false
    static let networkProtectionEnforced = true
    static let deviceEnvironmentEnforced = true
    static let apiOrigin = "https://aimlockhzz.site"
    static let apiHost = "aimlockhzz.site"
    static let tlsLeafPin = "SjzSZU44vxnR21HP6KwHfgfMQGx76tNxVt9eliXroMk="
    // Exact leaf and WE1 intermediate DER digests, verified with normal TLS
    // hostname/CA validation on 2026-12-03. Never include a general root CA.
    // ATS additionally pins WE1's SPKI in Info.plist; plan rotations before
    // replacing WE1 or release an updated app to recover from a pin mismatch.
    static let tlsCertificatePins: Set<String> = [
        tlsLeafPin,
        "l2WN6MaN+pis4eUCimPVShqukRs+IUcQdsaFDNCMurQ=", // Let's Encrypt YE2 intermediate
        "D8CQHMorrp6f27AtUNAvEJT3s2ZyCGmRueiXYm3EhfA=" // ISRG Root YE cross-sign
    ]
    static func permitsCertificatePins(_ pins: [String]) -> Bool {
        !tlsCertificatePins.isDisjoint(with: pins)
    }
    static let signingKeyId = "astra-rsa-2026-01"
    static let signingPublicKeyPKCS1Base64 = "MIIBCgKCAQEAxF0kg3/mMZY//nPiXgj7YnZEEDJ0aiDdiNfw3cUgJfxeeBmA6+1C51Xd/fX3rI6zoIDzjt9o+Dmb/YiySHBEBwyicCXC1zeEF9m3Jo5ybaS5sEgQvUWF0v4QM8CoEuj3hGzgNDfOwRrWBcPSrPzEJTsjcUt8X/azC5MVFgVV6maJHcV1MH/i7ywzkNH7CtU1p246PQEg1KyF89kHbpWa0N8/D/DDeG5viLKlB4OxBlm/ZVDITaWqGoRVlq8QuuXUCfdHOY2Rl7I3P/bT0Wsmibek0RSUnmEW+AzUsEbqK882hbjHS4JPMIE4YViuhxMF9gqHiQ65pHrxCenGP5nXUwIDAQAB"
    static let productSecret = "aimlock-hzz"
    static var isConfigured: Bool { true }
    /// Legacy aliases remain available for compatibility; preparation loads its
    /// actual targets from the current authenticated catalog.
    static var protectedBundleIDs: [String] {
        ["ffth", "ffmax", "capcut"].compactMap { protectedBundleID(forVariant: $0) }.sorted()
    }
    static func protectedBundleID(forVariant variant: String) -> String? {
        switch variant {
        case "ffth": return "com.dts.freefireth"
        case "ffmax": return "com.dts.freefiremax"
        case "capcut": return "com.lemon.lvoverseas"
        default:
            let prefix = "bundle:"
            guard variant.hasPrefix(prefix) else { return nil }
            let bundleID = String(variant.dropFirst(prefix.count))
            return isValidProtectedBundleID(bundleID) ? bundleID : nil
        }
    }

    /// Matches the server package-target grammar without normalizing identity.
    /// Every component is ASCII alphanumeric with optional interior hyphens.
    static func isValidProtectedBundleID(_ bundleID: String) -> Bool {
        let bytes = Array(bundleID.utf8)
        guard !bytes.isEmpty, bytes.count <= 255 else { return false }
        var componentLength = 0
        var lastWasHyphen = false
        var dots = 0
        for byte in bytes {
            switch byte {
            case 48...57, 65...90, 97...122:
                componentLength += 1
                lastWasHyphen = false
            case 45:
                guard componentLength > 0 else { return false }
                componentLength += 1
                lastWasHyphen = true
            case 46:
                guard componentLength > 0, !lastWasHyphen else { return false }
                dots += 1
                componentLength = 0
                lastWasHyphen = false
            default:
                return false
            }
        }
        return dots >= 1 && componentLength > 0 && !lastWasHyphen
    }

    /// Arbitrary application targets apply only to packages. Native payloads
    /// keep their existing game-specific destination and restore contracts.
    static func permitsProtectedArtifact(variant: String, kind: String) -> Bool {
        switch kind {
        case "package": return protectedBundleID(forVariant: variant) != nil
        case "mod", "original": return variant == "ffth" || variant == "ffmax"
        default: return false
        }
    }

    /// The authenticated artifact target must bind every declared package target.
    /// A valid identifier alone never authorizes a package for another app.
    static func permitsProtectedPackage(variant: String, bundleIDs: [String]) -> Bool {
        guard let expected = protectedBundleID(forVariant: variant), !bundleIDs.isEmpty else { return false }
        return bundleIDs.allSatisfy { $0 == expected }
    }
}
