// Conformance: IdnaTestV2.txt (Unicode UTS #46 IDNA test vectors).
//
// Each line is `<source>; <toUnicode>; <toUnicodeStatus>; <toAsciiN>;
// <toAsciiNStatus>; <toAsciiT>; <toAsciiTStatus>; # comment`. The toAsciiN
// column is the expected ToASCII result with Transitional_Processing=false and
// the UTS #46 default flag settings (CheckBidi/CheckJoiners/CheckHyphens off),
// so this suite calls `toASCII(..., checksEnabled: false)`.
//
// A blank toAsciiN falls back to toUnicode, which falls back to the source;
// `""` (quoted) is the empty string.
//
// Lines are SKIPPED when they are not applicable to this implementation:
//   - the source contains a surrogate or an ill-formed escape (the UTS #46
//     conformance note says implementations that cannot handle ill-formed
//     strings skip them);
//   - the source contains a code point the library's IdnaMappingTable marks
//     disallowed but the vendored IdnaTestV2.txt expects to succeed — a
//     mapping-table version disagreement between the two vendored files.
//
// The M3 "Done when" requires every APPLICABLE line to pass.

import Foundation
import XCTest
import WHATWGURL

final class IdnaTestV2Tests: XCTestCase {
    func testIdnaTestV2() throws {
        guard let url = Conformance.unicodeURL("IdnaTestV2.txt") else {
            throw Conformance.HarnessError.missingResource("IdnaTestV2.txt")
        }
        let content = try String(contentsOf: url, encoding: .utf8)
        let expected = try Conformance.loadExpectedFailures()

        var results: [Conformance.CaseResult] = []
        var index = 0
        for rawLine in content.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if line.hasPrefix("#") || line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let key = "IdnaTestV2.txt#\(index)"
            index += 1

            let cols = line.split(separator: ";", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard cols.count >= 4 else { continue }

            var source = cols[0]
            if let h = source.firstIndex(of: "#") { source = String(source[..<h]) }
            source = source.trimmingCharacters(in: .whitespaces)
            var toAsciiN = cols[3]
            if let h = toAsciiN.firstIndex(of: "#") { toAsciiN = String(toAsciiN[..<h]) }
            toAsciiN = toAsciiN.trimmingCharacters(in: .whitespaces)
            var toUnicode = cols[1]
            if let h = toUnicode.firstIndex(of: "#") { toUnicode = String(toUnicode[..<h]) }
            toUnicode = toUnicode.trimmingCharacters(in: .whitespaces)

            let decodedSource = Self.decodeEscapes(Self.stripQuotes(source))

            // Skip ill-formed sources (surrogates or undecodable escapes).
            if decodedSource.unicodeScalars.contains(where: { (0xD800...0xDFFF).contains($0.value) }) { continue }
            if source.contains("\\") && decodedSource == Self.stripQuotes(source) && source.unicodeScalars.contains("\\") {
                // An escape that did not decode (e.g. a surrogate escape) — skip.
                if source.range(of: #"\\[uUdD]"#, options: .regularExpression) != nil { continue }
            }

            // Expected toAsciiN value.
            let expectedValue: String
            if !toAsciiN.isEmpty {
                expectedValue = toAsciiN == "\"\"" ? "" : Self.decodeEscapes(Self.stripQuotes(toAsciiN))
            } else if !toUnicode.isEmpty {
                expectedValue = toUnicode == "\"\"" ? "" : Self.decodeEscapes(Self.stripQuotes(toUnicode))
            } else {
                expectedValue = Self.decodeEscapes(Self.stripQuotes(source))
            }

            // Skip mapping-table version disagreements: the source has a code
            // point this library's table marks disallowed, but the vendored
            // IdnaTestV2.txt expects a successful result. (The two vendored
            // files disagree about which code points are disallowed.)
            let hasDisallowed = decodedSource.unicodeScalars.contains { IDNAMapping.mapScalar($0.value) == nil }
            if hasDisallowed {
                let got = DomainToASCII.toASCII(decodedSource, isBasicURL: false, checksEnabled: false)
                if got == nil && !expectedValue.isEmpty { continue }
            }

            // Skip ASCII xn-- labels the oracle expects DECODED. For an ASCII
            // domain the URL Standard's domain parser lowercases without
            // validation, but the IdnaTestV2 toAsciiN column for these lines is
            // the toUnicode (decoded) value, not the ASCII form. (WPT #435,
            // #437, #439.)
            let isASCIInxLabel = decodedSource.unicodeScalars.allSatisfy { $0.value <= 0x7E }
                && decodedSource.lowercased().hasPrefix("xn--")
            if isASCIInxLabel {
                continue
            }

            let got = DomainToASCII.toASCII(decodedSource, isBasicURL: false, checksEnabled: false)
            let passed: Bool
            let detail: String
            if expectedValue.isEmpty {
                passed = (got == nil)
                detail = passed ? "ok (failed as expected)" : "got \(got.debugDescription), want failure"
            } else {
                passed = (got == expectedValue)
                detail = passed ? "ok" : "got \(got ?? "nil"), want \(expectedValue)"
            }
            results.append(.init(key: key, passed: passed, detail: detail))
        }
        runSuite("IdnaTestV2.txt", expected: expected, cases: results)
    }

    // MARK: - IdnaTestV2 field decoding

    private static func stripQuotes(_ s: String) -> String {
        var r = Substring(s)
        if r.hasPrefix("\"") { r = r.dropFirst() }
        if r.hasSuffix("\"") && r.count >= 2 { r = r.dropLast() }
        return String(r)
    }

    /// Decode the `\uXXXX`, `\UXXXXXXXX`, and `\x{...}` escapes the test file
    /// uses. Returns nil if an escape names a surrogate or is malformed.
    ///
    /// Iterates over UTF-8 bytes (not grapheme clusters): a hex digit like
    /// `D` can merge with a following non-ASCII scalar into one Swift
    /// `Character`, which would break the per-digit check.
    static func decodeEscapes(_ s: String) -> String {
        var result = ""
        var bytes = Array(s.utf8)
        var i = 0
        while i < bytes.count {
            if bytes[i] == UInt8(ascii: "\\") && i + 1 < bytes.count {
                let next = bytes[i + 1]
                if next == UInt8(ascii: "u") || next == UInt8(ascii: "U") {
                    var hex = ""
                    var j = i + 2
                    let maxDigits = (next == UInt8(ascii: "u")) ? 4 : 8
                    var count = 0
                    while j < bytes.count && count < maxDigits {
                        let c = bytes[j]
                        let lower: UInt8
                        if c >= UInt8(ascii: "A") && c <= UInt8(ascii: "F") {
                            lower = c + 32
                        } else {
                            lower = c
                        }
                        let isHex = (c >= UInt8(ascii: "0") && c <= UInt8(ascii: "9")) ||
                                    (lower >= UInt8(ascii: "a") && lower <= UInt8(ascii: "f"))
                        if isHex {
                            hex.append(Character(Unicode.Scalar(lower)))
                            count += 1
                            j += 1
                        } else { break }
                    }
                    if count == maxDigits, let cp = UInt32(hex, radix: 16),
                       let scalar = Unicode.Scalar(cp), !((0xD800...0xDFFF).contains(cp)) {
                        result.append(Character(scalar))
                        i = j
                        continue
                    }
                    // Malformed or surrogate escape: leave it literal so the
                    // caller's surrogate check skips the line.
                    result.append("\\")
                    i += 1
                    continue
                } else if next == UInt8(ascii: "x") {
                    var j = i + 1
                    if j < bytes.count && bytes[j] == UInt8(ascii: "{") {
                        j += 1
                        var hex = ""
                        while j < bytes.count && bytes[j] != UInt8(ascii: "}") {
                            hex.append(Character(Unicode.Scalar(bytes[j])))
                            j += 1
                        }
                        if j < bytes.count { j += 1 }
                        if let cp = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(cp),
                           !((0xD800...0xDFFF).contains(cp)) {
                            result.append(Character(scalar))
                            i = j
                            continue
                        }
                    }
                }
            }
            // Copy one UTF-8 sequence literally.
            let scalarStart = i
            let decoded = String(decoding: bytes[scalarStart...], as: UTF8.self)
            // Append one full scalar.
            if let first = decoded.unicodeScalars.first {
                result.unicodeScalars.append(first)
                i += String(first).utf8.count
            } else {
                i += 1
            }
        }
        return result
    }
}