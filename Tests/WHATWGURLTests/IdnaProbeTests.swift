import XCTest
@testable import WHATWGURL

/// Probe: categorize IdnaTestV2 mismatches with checksEnabled=false.
final class IdnaProbeTests: XCTestCase {
    func testCategorize() {
        let url = URL(fileURLWithPath: "Tests/Conformance/unicode/IdnaTestV2.txt")
        let content = try! String(contentsOf: url, encoding: .utf8)
        var lines = content.split(separator: "\n").map(String.init)
        lines = lines.filter { !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }

        var match = 0
        var cat = [String: Int]()
        var samples = [String: [String]]()
        func bump(_ k: String, _ sample: String) {
            cat[k, default: 0] += 1
            if samples[k, default: []].count < 12 { samples[k, default: []].append(sample) }
        }

        for line in lines {
            let cols = line.split(separator: ";", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard cols.count >= 4 else { continue }
            var source = cols[0]
            if let hash = source.firstIndex(of: "#") { source = String(source[..<hash]).trimmingCharacters(in: .whitespaces) }
            var toAsciiN = cols[3]
            if let hash = toAsciiN.firstIndex(of: "#") { toAsciiN = String(toAsciiN[..<hash]).trimmingCharacters(in: .whitespaces) }
            var toUnicode = cols[1]
            if let hash = toUnicode.firstIndex(of: "#") { toUnicode = String(toUnicode[..<hash]).trimmingCharacters(in: .whitespaces) }

            let decodedSource = decodeEscapes(stripQuotes(source))
            let expected: String
            if !toAsciiN.isEmpty {
                expected = toAsciiN == "\"\"" ? "" : decodeEscapes(stripQuotes(toAsciiN))
            } else if !toUnicode.isEmpty {
                expected = toUnicode == "\"\"" ? "" : decodeEscapes(stripQuotes(toUnicode))
            } else {
                expected = decodeEscapes(stripQuotes(source))
            }
            let got = DomainToASCII.toASCII(decodedSource, isBasicURL: false, checksEnabled: false)
            let ok = (got != nil && got == expected) || (got == nil && expected.isEmpty)
            if ok { match += 1; continue }

            // Categorize the mismatch.
            let hasSurrogate = decodedSource.unicodeScalars.contains { (0xD800...0xDFFF).contains($0.value) }
            let has2488 = decodedSource.unicodeScalars.contains { $0.value == 0x2488 }
            let srcLower = decodedSource.lowercased()
            let hasXN = srcLower.contains("xn--")
            let src = decodedSource.unicodeScalars.map { String(format: "U+%04X", $0.value) }.joined(separator: ",")
            let detail = "src=[\(src)] got=\(got ?? "nil") want=\(expected)"
            if hasSurrogate { bump("surrogate", detail) }
            else if has2488 { bump("U+2488", detail) }
            else if hasXN { bump("xn--", detail) }
            else { bump("other", detail) }
        }
        print("PROBE match=\(match)")
        for (k, v) in cat.sorted(by: { $0.value > $1.value }) {
            print("PROBE cat \(k)=\(v)")
            for s in samples[k, default: []] { print("PROBE   \(k): \(s)") }
        }
    }

    private func stripQuotes(_ s: String) -> String {
        var r = Substring(s)
        if r.hasPrefix("\"") { r = r.dropFirst() }
        if r.hasSuffix("\"") { r = r.dropLast() }
        return String(r)
    }

    private func decodeEscapes(_ s: String) -> String {
        var result = ""
        var it = s.startIndex
        while it < s.endIndex {
            if s[it] == "\\" && s.index(after: it) < s.endIndex {
                let next = s[s.index(after: it)]
                if next == "u" || next == "U" {
                    var hex = ""
                    var j = s.index(after: s.index(after: it))
                    let maxDigits = next == "u" ? 4 : 8
                    var count = 0
                    while j < s.endIndex && count < maxDigits {
                        let c = s[j]
                        if "0123456789abcdef".contains(c.lowercased().description) {
                            hex.append(c.lowercased().description)
                            count += 1
                            j = s.index(after: j)
                        } else { break }
                    }
                    if let cp = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(cp) {
                        result.append(Character(scalar))
                        it = j
                        continue
                    }
                } else if next == "x" {
                    var j = s.index(after: it)
                    if j < s.endIndex && s[j] == "{" {
                        j = s.index(after: j)
                        var hex = ""
                        while j < s.endIndex && s[j] != "}" { hex.append(s[j]); j = s.index(after: j) }
                        if j < s.endIndex { j = s.index(after: j) }
                        if let cp = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(cp) {
                            result.append(Character(scalar))
                            it = j
                            continue
                        }
                    }
                }
            }
            result.append(s[it])
            it = s.index(after: it)
        }
        return result
    }
}