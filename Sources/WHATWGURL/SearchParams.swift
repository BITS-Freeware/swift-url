// Query-parameter parsing and serialization for swift-url.
//
// M2 (T1): the harness's `searchParams` field is the query's
// `application/x-www-form-urlencoded` serialization, not the raw query. This
// file holds that serialization (and the matching parse) as internal code so
// M5's `SearchParams` type builds on it.

import Foundation

enum FormURLEncoded {
    /// Serialize `pairs` as `application/x-www-form-urlencoded`: each name and
    /// value is percent-encoded with the form-urlencoded percent-encode set,
    /// then joined as `name=value` pairs separated by `&`. A `+` in the input
    /// is NOT decoded to a space here (that is the parse side); serialization
    /// emits `+` for U+0020 (space) per the set.
    static func serialize(_ pairs: [(name: String, value: String)]) -> String {
        var out = ""
        for (i, pair) in pairs.enumerated() {
            if i > 0 { out.append("&") }
            out.append(encodeComponent(pair.name))
            out.append("=")
            out.append(encodeComponent(pair.value))
        }
        return out
    }

    /// Percent-encode one component with the form-urlencoded set, mapping
    /// U+0020 (space) to `+` as the serialization step does.
    static func encodeComponent(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for scalar in s.unicodeScalars {
            if scalar.value == 0x20 {
                out.append("+")
                continue
            }
            if PercentEncode.formUrlEncoded.contains(Int(scalar.value)) {
                for byte in utf8Bytes(of: scalar) {
                    out.append("%")
                    out.append(hexDigit(UInt8(byte) >> 4))
                    out.append(hexDigit(UInt8(byte) & 0x0F))
                }
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// The `searchParams` serialization of a raw query string (the text after
    /// `?`). The query is parsed into `name=value` pairs (splitting on `&` and
    /// the first `=` of each pair) and re-serialized. This is what the harness
    /// compares against the `searchParams` field.
    static func searchParams(ofQuery query: String) -> String {
        let pairs = parseQuery(query)
        return serialize(pairs)
    }

    /// Parse a query string into `name=value` pairs. Each `&`-separated token
    /// is split on its first `=`; a token with no `=` is a name with an empty
    /// value. Percent-decoding is applied to names and values (the URL
    /// Standard's query parser decodes `%XX`; `+` becomes a space).
    static func parseQuery(_ query: String) -> [(name: String, value: String)] {
        var pairs: [(name: String, value: String)] = []
        for token in query.split(separator: "&", omittingEmptySubsequences: false) {
            let s = String(token)
            if let eq = s.firstIndex(of: "=") {
                let name = String(s[..<eq])
                let value = String(s[s.index(after: eq)...])
                pairs.append((decodeComponent(name), decodeComponent(value)))
            } else {
                pairs.append((decodeComponent(s), ""))
            }
        }
        return pairs
    }

    /// Percent-decode a component: first replace `+` with a space, then
    /// percent-decode (`%XX` sequences become bytes, interpreted as UTF-8).
    /// The `+` replacement happens before percent-decoding per the URL
    /// Standard's parser, so `%2B` stays `+` while a literal `+` becomes a
    /// space.
    static func decodeComponent(_ s: String) -> String {
        // First: replace 0x2B (+) with 0x20 (SP).
        let plusReplaced = s.replacingOccurrences(of: "+", with: " ")
        // Then: percent-decode.
        var bytes: [UInt8] = []
        let scalars = Array(plusReplaced.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let sc = scalars[i]
            if sc.value == 0x25, i + 2 < scalars.count {
                if let h1 = hexValue(scalars[i + 1].value),
                   let h2 = hexValue(scalars[i + 2].value) {
                    bytes.append(UInt8((h1 << 4) | h2))
                    i += 3
                    continue
                }
            }
            for b in utf8Bytes(of: sc) { bytes.append(b) }
            i += 1
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func hexDigit(_ v: UInt8) -> Character {
        let digits = Array("0123456789ABCDEF")
        return digits[Int(v)]
    }

    private static func hexValue(_ v: UInt32) -> Int? {
        switch v {
        case 0x30...0x39: return Int(v - 0x30)
        case 0x41...0x46: return Int(v - 0x41 + 10)
        case 0x61...0x66: return Int(v - 0x61 + 10)
        default: return nil
        }
    }

    private static func utf8Bytes(of scalar: Unicode.Scalar) -> [UInt8] {
        let v = scalar.value
        if v < 0x80 { return [UInt8(v)] }
        if v < 0x800 {
            return [UInt8(0xC0 | (v >> 6)), UInt8(0x80 | (v & 0x3F))]
        }
        if v < 0x10000 {
            return [UInt8(0xE0 | (v >> 12)), UInt8(0x80 | ((v >> 6) & 0x3F)), UInt8(0x80 | (v & 0x3F))]
        }
        return [
            UInt8(0xF0 | (v >> 18)), UInt8(0x80 | ((v >> 12) & 0x3F)),
            UInt8(0x80 | ((v >> 6) & 0x3F)), UInt8(0x80 | (v & 0x3F)),
        ]
    }
}
