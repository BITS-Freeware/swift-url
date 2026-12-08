// Diagnostic: prints every urltestdata.json case whose href (or failure)
// differs from the expected one, with its base and our base's href.
// It never fails. Run it with:
//   swift test --filter URLDiagTests 2>&1 | grep '^DIAG'
// and compare the cases with docs/M2-failures.md.

import Foundation
import XCTest
import WHATWGURL

final class URLDiagTests: XCTestCase {
    func testPrintMismatches() throws {
        let data = try Conformance.loadRaw("urltestdata.json")
        let all = try JSONSerialization.jsonObject(with: data) as? [Any] ?? []
        let cases = all.compactMap { $0 as? [String: Any] }
        var mismatches = 0
        for (index, c) in cases.enumerated() {
            guard let input = c["input"] as? String else { continue }
            var base: WebAddress? = nil
            var baseHref = ""
            if let b = c["base"] as? String {
                let (u, e) = WebAddress.parse(b)
                base = u
                baseHref = u?.href ?? "FAIL(\(e ?? "?"))"
            }
            let (url, err) = WebAddress.parse(input, base: base)
            let got = url?.href ?? "FAIL(\(err ?? "?"))"
            let want = (c["failure"] as? Bool == true) ? "FAIL" : (c["href"] as? String ?? "")
            let same = want == "FAIL" ? url == nil : got == want
            if same { continue }
            mismatches += 1
            print("DIAG #\(index) input=\(String(reflecting: input)) base=\(String(reflecting: c["base"] as? String ?? "")) ourBase=\(String(reflecting: baseHref)) got=\(String(reflecting: got)) want=\(String(reflecting: want))")
        }
        print("DIAG href mismatches: \(mismatches) of \(cases.count)")
    }
}
