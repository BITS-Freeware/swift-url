// Benchmark (M6): parse and serialize the whole of `urltestdata.json` 1,000
// times, and a generated list of 100,000 realistic URLs, recording the times
// in `docs/PERF.md`. Run with `swift run -c release Benchmark`.
//
// The benchmark reads `urltestdata.json` from the Conformance bundle's `wpt`
// directory when run from the package root; otherwise it generates a fixed
// list of URLs so it stays runnable without the test resources.

import Foundation
import WHATWGURL

@main
struct Benchmark {
    static func main() {
        let urls = loadURLs()
        print("loaded \(urls.count) URLs")

        // Parse + serialize the whole list 1,000 times.
        let iterations = 1000
        var totalBytes = 0
        let parseStart = Date()
        for _ in 0..<iterations {
            for input in urls {
                if let url = WebAddress(input) {
                    totalBytes += url.href.utf8.count
                }
            }
        }
        let parseElapsed = Date().timeIntervalSince(parseStart)
        let perPass = parseElapsed / Double(iterations)
        print(String(
            format: "parse+serialize %d URLs x %d: %.3f s total, %.6f s/pass (%.0f URLs/s)",
            urls.count, iterations, parseElapsed, perPass,
            Double(urls.count) * Double(iterations) / parseElapsed))

        // A generated list of 100,000 realistic URLs.
        let generated = generateURLs(count: 100_000)
        let genStart = Date()
        var genBytes = 0
        for input in generated {
            if let url = WebAddress(input) {
                genBytes += url.href.utf8.count
            }
        }
        let genElapsed = Date().timeIntervalSince(genStart)
        print(String(
            format: "generated %d URLs: %.3f s (%.0f URLs/s)",
            generated.count, genElapsed, Double(generated.count) / genElapsed))
        _ = totalBytes
        _ = genBytes
    }

    /// The `urltestdata.json` inputs when the resource is reachable, else a
    /// fixed fallback list.
    static func loadURLs() -> [String] {
        // Look for the Conformance bundle's wpt directory relative to the
        // package root. When absent, use a fixed list.
        let candidates = [
            "Tests/Conformance/wpt/urltestdata.json",
            ".build/checkouts/../Geist/Tests/Conformance/wpt/urltestdata.json",
        ]
        for path in candidates {
            if let data = FileManager.default.contents(atPath: path),
               let inputs = parseInputs(data) {
                return inputs
            }
        }
        return fallbackURLs
    }

    static func parseInputs(_ data: Data) -> [String]? {
        // urltestdata.json is a mixed array of strings (comments) and objects.
        // Extract the "input" field of each object with a lightweight scan.
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        var inputs: [String] = []
        var searchRange = text.startIndex..<text.endIndex
        while let range = text.range(of: "\"input\":", range: searchRange) {
            let after = range.upperBound
            // Skip whitespace to the opening quote.
            var i = after
            while i < text.endIndex, text[i] == " " || text[i] == "\n" || text[i] == "\t" {
                i = text.index(after: i)
            }
            guard i < text.endIndex, text[i] == "\"" else { continue }
            let start = text.index(after: i)
            guard let endQuote = text[start...].firstIndex(of: "\"") else { continue }
            let raw = String(text[start..<endQuote])
            // Unescape the common JSON escapes.
            inputs.append(unescape(raw))
            searchRange = text.index(after: endQuote)..<text.endIndex
        }
        return inputs.isEmpty ? nil : inputs
    }

    static func unescape(_ s: String) -> String {
        var out = ""
        var it = s.startIndex
        while it < s.endIndex {
            let c = s[it]
            if c == "\\", s.index(after: it) < s.endIndex {
                let n = s[s.index(after: it)]
                switch n {
                case "n": out.append("\n")
                case "t": out.append("\t")
                case "r": out.append("\r")
                case "\"": out.append("\"")
                case "\\": out.append("\\")
                case "/": out.append("/")
                case "u":
                    let hexStart = s.index(it, offsetBy: 2)
                    if let hexEnd = s.index(hexStart, offsetBy: 4, limitedBy: s.endIndex),
                       hexEnd <= s.endIndex {
                        let hex = String(s[hexStart..<hexEnd])
                        if let v = UInt32(hex, radix: 16), let sc = Unicode.Scalar(v) {
                            out.unicodeScalars.append(sc)
                        }
                        it = hexEnd
                        continue
                    }
                default: out.append(n)
                }
                it = s.index(it, offsetBy: 2)
            } else {
                out.append(c)
                it = s.index(after: it)
            }
        }
        return out
    }

    /// A fixed list used when the resource is not reachable.
    static let fallbackURLs: [String] = [
        "https://example.com/", "http://example.com/path?q=1#f",
        "https://user:pass@example.com:8080/a/b/c", "ftp://ftp.example.org/pub/",
        "file:///usr/local/share/", "ws://example.com/socket",
        "https://example.com/%41%42/%C3%A9", "http://[::1]:8080/ipv6",
        "non-spec:/some/path", "data:text/plain,hello",
    ]

    /// Generate `count` realistic URLs by varying a small set of templates.
    static func generateURLs(count: Int) -> [String] {
        let templates = [
            "https://example.com/page/\(0)",
            "http://example.com/path?query=\(0)&other=1#frag",
            "https://user\(0):secret@example.com:8443/deep/path/segments",
            "https://xn--example-\(0).com/unicode",
            "http://192.168.\(0).\(1):8080/local",
        ]
        var out: [String] = []
        out.reserveCapacity(count)
        var i = 0
        while out.count < count {
            let t = templates[i % templates.count]
            out.append(String(format: t, i % 256, (i / 256) % 256))
            i += 1
        }
        return out
    }
}