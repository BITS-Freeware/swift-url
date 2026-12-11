// The `SearchParams` type (M5): the operations of `URLSearchParams` over an
// ordered list of `application/x-www-form-urlencoded` name/value pairs, kept
// in sync with a `WebAddress`'s query.
//
// The pair list is the single source of truth. `toString()` serializes it with
// the form-urlencoded set; `sync(to:)` parses a `WebAddress`'s query into the
// list, and `apply(to:)` writes the list back into a `WebAddress`'s query.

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

    /// True when the pair list is empty or holds a single pair whose name and
    /// value are both empty (the WHATWG treats that as an empty query).
    static func isEmpty(_ pairs: [(name: String, value: String)]) -> Bool {
        pairs.isEmpty || (pairs.count == 1 && pairs[0].name.isEmpty && pairs[0].value.isEmpty)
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
            // An empty token (from a leading, trailing, or doubled "&") is
            // skipped: the URL Standard's parser produces no pair for it.
            if s.isEmpty { continue }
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

/// An ordered collection of `application/x-www-form-urlencoded` name/value
/// pairs with the operations of the WHATWG `URLSearchParams` interface.
public final class SearchParams: CustomStringConvertible, Hashable, Sendable {
    /// The pairs in insertion order. Names and values are stored percent-
    /// DECODED (the decoded form the API returns); `toString()` re-encodes.
    private var pairs: [(name: String, value: String)]

    /// Create empty.
    public init() {
        pairs = []
    }

    /// Create from a query string. A single leading `?` is removed; the rest
    /// is parsed into pairs (splitting on `&` and each pair's first `=`, a
    /// token with no `=` being a name with an empty value). Percent-decoding
    /// is applied to names and values (`+` becomes a space). An empty query
    /// (or one that is just `?`) yields no pairs.
    public init(_ query: String) {
        var input = query
        if input.hasPrefix("?") { input.removeFirst() }
        if input.isEmpty {
            pairs = []
            return
        }
        pairs = FormURLEncoded.parseQuery(input)
    }

    /// The number of pairs (the WHATWG `size`).
    public var count: Int { pairs.count }

    /// The serialized form (the WHATWG `toString`): each pair as
    /// `name=value`, percent-encoded with the form-urlencoded set, joined by
    /// `&`.
    public var description: String {
        FormURLEncoded.serialize(pairs)
    }

    /// The first value for `name`, or `nil` when the name is absent (the
    /// WHATWG `get`).
    public func get(_ name: String) -> String? {
        for p in pairs where p.name == name { return p.value }
        return nil
    }

    /// All values for `name`, in order (the WHATWG `getAll`).
    public func getAll(_ name: String) -> [String] {
        pairs.filter { $0.name == name }.map { $0.value }
    }

    /// True when at least one pair has `name` (the WHATWG `has`).
    public func has(_ name: String) -> Bool {
        pairs.contains { $0.name == name }
    }

    /// Append a pair (the WHATWG `append`).
    public func append(_ name: String, _ value: String) {
        pairs.append((name, value))
    }

    /// Set the single value for `name`: the first existing pair takes the
    /// value and every later pair with that name is removed; when the name is
    /// absent a pair is appended (the WHATWG `set`).
    public func set(_ name: String, _ value: String) {
        var seen = false
        var result: [(name: String, value: String)] = []
        for p in pairs {
            if p.name == name {
                if !seen {
                    result.append((name, value))
                    seen = true
                }
                // Later duplicates are dropped.
            } else {
                result.append(p)
            }
        }
        if !seen { result.append((name, value)) }
        pairs = result
    }

    /// Remove every pair with `name` (the WHATWG `delete`).
    public func delete(_ name: String) {
        pairs.removeAll { $0.name == name }
    }

    /// True when at least one pair has `name` and exactly `value` (the
    /// WHATWG two-argument `has`).
    public func has(_ name: String, _ value: String) -> Bool {
        pairs.contains { $0.name == name && $0.value == value }
    }

    /// Remove every pair with `name` and exactly `value` (the WHATWG
    /// `delete` with a value).
    public func delete(_ name: String, value: String) {
        pairs.removeAll { $0.name == name && $0.value == value }
    }

    /// Sort the pairs by their UTF-16 code units, names before values, then
    /// by value (the WHATWG `sort`, which matches the WPT's code-unit order).
    public func sort() {
        pairs.sort { a, b in
            let an = Array(a.name.unicodeScalars), bn = Array(b.name.unicodeScalars)
            if an != bn { return Self.utf16Less(an, bn) }
            return Self.utf16Less(Array(a.value.unicodeScalars), Array(b.value.unicodeScalars))
        }
    }

    /// Iterate the pairs in order (the WHATWG `forEach`).
    public func forEach(_ body: (_ name: String, _ value: String) -> Void) {
        for p in pairs { body(p.name, p.value) }
    }

    /// The pairs as an ordered array of `(name, value)`.
    public var allPairs: [(name: String, value: String)] { pairs }

    // MARK: URL synchronization

    /// Replace the pairs from `url`'s query (a `nil` query is empty).
    public func sync(to url: WebAddress) {
        guard let q = url.url.query else { pairs = []; return }
        pairs = FormURLEncoded.parseQuery(q)
    }

    /// Write the pairs into `url`'s query, replacing it. An empty pair list
    /// clears the query (sets it to `nil`).
    public func apply(to url: inout WebAddress) {
        if pairs.isEmpty {
            url.url.query = nil
            return
        }
        url.url.query = description
    }

    // MARK: Hashable / Sendable

    public static func == (lhs: SearchParams, rhs: SearchParams) -> Bool {
        lhs.pairs.count == rhs.pairs.count
            && zip(lhs.pairs, rhs.pairs).allSatisfy { $0.0 == $0.1 }
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(pairs.map { "\($0.name)\u{1F}\($0.value)" })
    }

    /// Compare two scalar lists by UTF-16 code unit sequence (the WPT's sort
    /// order: a scalar above U+FFFF is two code units, so it sorts after a
    /// BMP scalar of a lower code point but can sort before a higher one).
    private static func utf16Less(_ a: [Unicode.Scalar], _ b: [Unicode.Scalar]) -> Bool {
        let ua = a.flatMap { utf16Units(of: $0) }
        let ub = b.flatMap { utf16Units(of: $0) }
        return ua.lexicographicallyPrecedes(ub)
    }

    private static func utf16Units(of scalar: Unicode.Scalar) -> [UInt16] {
        let v = scalar.value
        if v < 0x10000 { return [UInt16(v)] }
        let vp = v - 0x10000
        return [UInt16(0xD800 + (vp >> 10)), UInt16(0xDC00 + (vp & 0x3FF))]
    }
}