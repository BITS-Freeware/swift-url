// Punycode (RFC 3492) encoding, used by IDNA ToASCII for non-ASCII labels.
//
// Only encoding is needed here (the URL Standard's domain-to-ASCII never
// decodes). This is a direct transliteration of the RFC's encoding
// pseudocode (sections 3.1–3.4 and 6.3), cross-checked against the vendored
// toascii.json oracle.

import Foundation

/// Punycode, per RFC 3492.
public enum Punycode {
    private static let digits: [Unicode.Scalar] = Array("abcdefghijklmnopqrstuvwxyz0123456789".unicodeScalars)
    private static let base: UInt64 = 36
    private static let tmin: UInt64 = 1
    private static let tmax: UInt64 = 26
    private static let skew: UInt64 = 38
    private static let damp: UInt64 = 700
    private static let initialBias: UInt64 = 72
    private static let initialN: UInt64 = 0x80

    /// Encode a label into its Punycode form (without the `xn--` prefix):
    /// the basic code points, a `-` delimiter, then the extended code points
    /// encoded as generalized variable-length integers.
    ///
    /// - Returns: nil on arithmetic overflow, which valid Unicode input
    ///   cannot reach.
    public static func encode(_ input: String) -> String? {
        let scalars = Array(input.unicodeScalars)

        // 3.1 Basic code point segregation.
        var baseScalars: [Unicode.Scalar] = []
        var extendedSet = Set<UInt32>()
        for scalar in scalars {
            if scalar.value < initialN {
                baseScalars.append(scalar)
            } else {
                extendedSet.insert(scalar.value)
            }
        }
        let extended = extendedSet.sorted()

        // 3.2 Insertion unsort coding: one delta per extended code point.
        // Deltas are signed: `index - oldindex` can be negative when a later
        // extended code point's first occurrence sorts before the previous
        // code point's last occurrence.
        var deltas: [Int64] = []
        var oldchar: UInt32 = UInt32(initialN)
        var oldindex = -1
        for char in extended {
            // curlen = how many code points of the input are below `char`.
            let curlen = scalars.filter { $0.value < char }.count
            var delta = Int64(curlen + 1) &* Int64(char &- oldchar)
            var index = -1
            var pos = -1
            while true {
                let found = selectiveFind(scalars, char: char, index: index, pos: pos)
                if found.0 == -1 { break }
                delta &+= Int64(found.0 - oldindex)
                deltas.append(delta &- 1)
                oldindex = found.0
                delta = 0
                index = found.0
                pos = found.1
            }
            oldchar = char
        }

        // 3.3/3.4 Bias adaptation and generalized variable-length integers.
        // The generalized integer and bias adaptation use unsigned arithmetic
        // (RFC 3492 section 6.1: "delta" here is always non-negative after
        // the insertion sort, because each delta is the gap to the next
        // code point plus the number of insertions).
        var bias = initialBias
        var out: [Unicode.Scalar] = []
        out.append(contentsOf: baseScalars)
        if !baseScalars.isEmpty {
            out.append("-")
        }
        for (i, signedDelta) in deltas.enumerated() {
            guard signedDelta >= 0 else { return nil }
            let delta = UInt64(signedDelta)
            // generate_generalized_integer(delta, bias)
            var n = delta
            var j: UInt64 = 0
            while true {
                let t = clampT(j, bias)
                if n < t {
                    out.append(digit(n))
                    break
                }
                let digitValue = t &+ (n &- t) % (base &- t)
                guard digitValue < base else { return nil }
                out.append(digit(digitValue))
                n = (n &- t) / (base &- t)
                j &+= 1
                if j > 1_000_000 { return nil }
            }
            // adapt(delta, first, numchars)
            var a = delta
            if i == 0 {
                a /= damp
            } else {
                a /= 2
            }
            a &+= a / UInt64(baseScalars.count + i + 1)
            var divisions: UInt64 = 0
            while a > ((base &- tmin) * tmax) / 2 {
                a /= base &- tmin
                divisions &+= base
                if divisions > 1_000_000 { return nil }
            }
            bias = divisions &+ (base &* a) / (a &+ skew)
        }

        return String(String.UnicodeScalarView(out))
    }

    /// t(j, bias) = clamp(base * (j + 1) - bias, tmin, tmax). Signed: the
    /// raw value can go negative on the first iterations.
    private static func clampT(_ j: UInt64, _ bias: UInt64) -> UInt64 {
        let raw = Int64(base) * Int64(j &+ 1) &- Int64(bias)
        if raw < Int64(tmin) { return tmin }
        if raw > Int64(tmax) { return tmax }
        return UInt64(raw)
    }

    /// digit(v) for v < base.
    private static func digit(_ v: UInt64) -> Unicode.Scalar {
        precondition(v < base)
        return digits[Int(v)]
    }

    /// selective_find from the RFC's insertion sort: the next occurrence of
    /// `char`, where `index` counts code points below `char` seen so far.
    private static func selectiveFind(_ scalars: [Unicode.Scalar], char: UInt32, index: Int, pos: Int) -> (Int, Int) {
        var idx = index
        var p = pos
        while true {
            p += 1
            if p == scalars.count { return (-1, -1) }
            let c = scalars[p].value
            if c == char { return (idx + 1, p) }
            if c < char { idx += 1 }
        }
    }
}