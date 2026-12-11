// Domain (host) handling and IDNA ToASCII.
//
// The URL Standard's "domain to ASCII" operation: for a non-IP host, apply
// IDNA (UTS #46) ToASCII. M2 handles ASCII domains (lowercased, validated);
// non-ASCII domains return nil until M3 implements IDNA against the vendored
// toascii.json and IdnaTestV2.txt oracles.

import Foundation

/// A parsed host, either an IP literal or a domain name.
public enum Domain: Sendable, Hashable {
    /// An IPv4 address (four dotted octets).
    case ipv4(Int, Int, Int, Int)
    /// An IPv6 address (16 bytes).
    case ipv6([UInt8])
    /// A domain name (the raw, not-yet-IDNA'd string).
    case domain(String)

    /// True when this is an IP literal.
    public var isIP: Bool {
        switch self {
        case .ipv4, .ipv6: return true
        case .domain: return false
        }
    }
}

/// IDNA ToASCII, per UTS #46.
///
/// M2: ASCII domains are lowercased and validated; non-ASCII domains return
/// nil (not implemented). M3 implements the full UTS #46 mapping against the
/// vendored `toascii.json` and `IdnaTestV2.txt` oracles.
public enum DomainToASCII {
    /// Convert a domain name to its ASCII form, per the URL Standard's
    /// "domain to ASCII" operation.
    ///
    /// - Parameters:
    ///   - input: The domain name (already lowercased by the parser for
    ///     special URLs; not lowercased for non-special URLs).
    ///   - isBasicURL: True when the URL is special. Affects whether a
    ///     pure-ASCII domain with a dot still goes through IDNA.
    ///   - checksEnabled: Whether to run the CheckBidi and CheckJoiners
    ///     label checks. The URL Standard sets both true; the UTS #46
    ///     ToASCII defaults (used by the IdnaTestV2 oracle) set both false.
    /// - Returns: The ASCII domain, or `nil` on failure (forbidden code
    ///   point, or a non-ASCII domain before M3).
    public static func toASCII(_ input: String, isBasicURL: Bool, checksEnabled: Bool = true) -> String? {
        // The URL parser already strips leading/trailing C0 controls from the
        // input, so this algorithm does not re-strip them: a C0 control that
        // survives (e.g. a NUL from a percent-decoded host) is a forbidden
        // domain code point and fails below.
        var domain = input

        // Step 2: apply UTS #46 mapping (IDNA). The URL Standard uses
        // Transitional_Processing=false, so deviation code points are kept
        // as-is (e.g. ß stays ß, not ss).
        guard let mapped = IDNAMapping.map(domain) else { return nil }
        domain = mapped

        // Step 3: normalize to NFC (UTS #46 ToASCII step 2). Foundation's
        // precomposedStringWithCanonicalMapping does canonical composition
        // and ordering; it is available on both macOS and Linux.
        domain = domain.precomposedStringWithCanonicalMapping

        // Step 4: an empty mapped domain is a failure (the URL Standard's
        // domain parser returns failure when the result is the empty string).
        if domain.isEmpty { return nil }

        // Step 5: run the UTS #46 label checks on the mapped, NFC-normalized
        // domain (before punycode encoding, which would erase the very
        // characters the checks look at). The URL Standard sets CheckBidi=true
        // and CheckJoiners=true; CheckHyphens follows beStrict (false for the
        // host parser), so hyphen checks are skipped. The IdnaTestV2 oracle
        // uses the UTS #46 defaults (both checks false), so it passes
        // checksEnabled: false.
        if checksEnabled {
            for s in splitOnDot(domain) {
                if !IDNAChecks.checkBidi(s) { return nil }
                if !IDNAChecks.checkJoiners(s) { return nil }
            }
        }

        // Step 6: for each label, if it is non-ASCII, punycode-encode it.
        // An `xn--` label in a NON-ASCII domain must decode to valid code
        // points (the URL Standard sets IgnoreInvalidPunycode=false, and
        // UTS #46 ToASCII only runs for non-ASCII domains). For an ASCII
        // domain the domain parser lowercases without validation, so xn--
        // labels pass through untouched.
        let inputIsASCII = input.unicodeScalars.allSatisfy { $0.value <= 0x7E }
        var labels: [String] = []
        for s in splitOnDot(domain) {
            if s.unicodeScalars.contains(where: { $0.value > 0x7E }) {
                // A non-ASCII label that looks like punycode is invalid
                // (IgnoreInvalidPunycode=false): the WPT rejects xn--tešla.
                // The IdnaTestV2 oracle (checksEnabled=false) does not apply
                // this check.
                if checksEnabled && s.lowercased().hasPrefix("xn--") { return nil }
                // Non-ASCII label: punycode-encode.
                guard let encoded = Punycode.encode(s) else { return nil }
                labels.append("xn--" + encoded)
            } else if checksEnabled && !inputIsASCII && s.lowercased().hasPrefix("xn--") {
                // ASCII punycode label in a non-ASCII domain: decode and
                // validate.
                let body = String(s.dropFirst(4))
                guard let decoded = PunycodeDecode.decode(body) else { return nil }
                // The decoded code points must be valid (not disallowed).
                for scalar in decoded.unicodeScalars {
                    guard IDNAMapping.mapScalar(scalar.value) != nil else { return nil }
                }
                labels.append(s)
            } else {
                labels.append(s)
            }
        }
        domain = labels.joined(separator: ".")

        // Step 7: the result must not contain a forbidden domain code point
        // (the URL Standard checks the mapped result, not the input). The
        // IdnaTestV2 oracle uses UTS #46 defaults, which do not include this
        // check, so it is skipped when checksEnabled is false.
        if checksEnabled, domain.contains(where: HostCodePoint.isForbiddenDomain) { return nil }

        // Step 8: return the ASCII domain. The URL Standard's domain parser
        // has no digit/dot check; the "ends in a number" check is in the host
        // parser (which then tries IPv4 parsing), not here.
        return domain
    }

    /// Split a string on U+002E at the code-point level. Swift's
    /// `split(separator:)` and `Character ==` work on grapheme clusters, so a
    /// "." followed by a combining mark would not split where IDNA expects;
    /// iterate over scalars instead.
    private static func splitOnDot(_ s: String) -> [String] {
        var result: [String] = []
        var current = ""
        for scalar in s.unicodeScalars {
            if scalar.value == 0x2E {
                result.append(current)
                current = ""
            } else {
                current.unicodeScalars.append(scalar)
            }
        }
        result.append(current)
        return result
    }

    /// True when `c` is a C0 control (U+0000–U+001F) or a space (U+0020).
    private static func isC0ControlOrSpace(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return a <= 0x20
    }
}
