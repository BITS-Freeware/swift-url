// Punycode (RFC 3492) decoding, used to validate `xn--` labels in IDNA
// ToASCII with IgnoreInvalidPunycode=false.
//
// Decoding is needed here to validate that an `xn--` label decodes to code
// points that are valid (not disallowed) in the UTS #46 mapping table.

import Foundation

/// Punycode decoding, per RFC 3492 (transliteration of the reference
/// insertion-sort decoder).
public enum PunycodeDecode {
    private static let base = 36
    private static let tmin = 1
    private static let tmax = 26
    private static let skew = 38
    private static let damp = 700

    /// Decode a Punycode label (without the `xn--` prefix).
    ///
    /// - Returns: the decoded string, or nil if the input is not valid
    ///   Punycode (bad digit, overflow, or a decoded code point above
    ///   U+10FFFF).
    public static func decode(_ input: String) -> String? {
        let scalars = Array(input.unicodeScalars)

        // Split at the last delimiter.
        var basicEnd = -1
        for (i, scalar) in scalars.enumerated() where scalar == "-" {
            basicEnd = i
        }
        var basic: [UInt32]
        var extended: [UInt32]
        if basicEnd == -1 {
            basic = []
            extended = scalars.map(\.value)
        } else {
            basic = Array(scalars.prefix(basicEnd)).map(\.value)
            guard basic.allSatisfy({ $0 < 0x80 }) else { return nil }
            extended = Array(scalars.suffix(from: basicEnd + 1)).map(\.value)
        }

        // 3.2 Insertion sort coding.
        var output = basic
        var char: UInt64 = 0x80
        var pos = -1
        var bias = 72
        var extpos = 0
        var first = true

        while extpos < extended.count {
            // decode_generalized_number: read one generalized variable-length
            // integer. `digit` accumulates digit*w; the loop ends when the
            // current digit is below t (RFC 3492 section 6.2d / 3.3).
            var digit: UInt64 = 0
            var w = 1
            var j = 0
            while true {
                guard extpos < extended.count else { return nil }
                let d = digitValue(extended[extpos])
                guard d != UInt64.max else { return nil }
                extpos += 1
                let t = clampT(j, bias)
                let add = d &* UInt64(w)
                guard add <= UInt64(UInt32.max) &- digit else { return nil }
                digit &+= add
                if d < UInt64(t) { break }
                guard w <= UInt64(UInt32.max) / UInt64(base - t) else { return nil }
                w = w &* (base - t)
                j += 1
                if j > 1_000_000 { return nil }
            }

            pos += Int(digit) + 1
            char &+= UInt64(pos / (output.count + 1))
            if char > 0x10FFFF { return nil }
            pos = pos % (output.count + 1)
            guard let inserted = Unicode.Scalar(UInt32(truncatingIfNeeded: char)) else { return nil }
            output.insert(inserted.value, at: min(pos, output.count))
            bias = adapt(delta: Int(digit), first: first, numchars: output.count)
            first = false
        }

        return decodeUTF32(output)
    }

    /// digit value for a Punycode digit character (case-insensitive).
    private static func digitValue(_ v: UInt32) -> UInt64 {
        if v >= 0x61 && v <= 0x7A { return UInt64(v - 0x61) }        // a-z
        if v >= 0x41 && v <= 0x5A { return UInt64(v - 0x41) }        // A-Z
        if v >= 0x30 && v <= 0x39 { return UInt64(v - 0x30 + 26) }   // 0-9
        return UInt64.max
    }

    /// t(j, bias) = clamp(base * (j + 1) - bias, tmin, tmax).
    private static func clampT(_ j: Int, _ bias: Int) -> Int {
        let raw = base * (j + 1) - bias
        if raw < tmin { return tmin }
        if raw > tmax { return tmax }
        return raw
    }

    /// RFC 3492 adapt: bias adaptation from the decoded delta.
    private static func adapt(delta: Int, first: Bool, numchars: Int) -> Int {
        var d = delta
        if first { d /= damp } else { d /= 2 }
        d += d / max(numchars, 1)
        var k = 0
        while d > ((base - tmin) * tmax) / 2 {
            d /= base - tmin
            k += base
        }
        return k + (base - tmin + 1) * d / (d + skew)
    }

    /// Decode UTF-32 code points into a String.
    private static func decodeUTF32(_ cps: [UInt32]) -> String? {
        var scalars: [Unicode.Scalar] = []
        scalars.reserveCapacity(cps.count)
        for cp in cps {
            guard let s = Unicode.Scalar(cp) else { return nil }
            scalars.append(s)
        }
        return String(String.UnicodeScalarView(scalars))
    }
}