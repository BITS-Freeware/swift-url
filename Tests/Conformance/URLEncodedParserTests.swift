// Conformance: urlencoded-parser.json (the URL Standard's
// `application/x-www-form-urlencoded` parser cases, extracted from the
// vendored `urlencoded-parser.any.js`).
//
// Each case is `{input, output}`: construct `SearchParams` from `input` and
// compare its pairs (name, value) against `output`.

import Foundation
import XCTest
import WHATWGURL

private struct URLEncodedCase: Decodable {
    let input: String
    let output: [[String]]
}

final class URLEncodedParserTests: XCTestCase {
    func testParser() throws {
        let cases = try Conformance.loadJSON("urlencoded-parser.json", as: [URLEncodedCase].self)
        var passed = 0
        var failed = 0
        for (i, c) in cases.enumerated() {
            let params = SearchParams(c.input)
            let got = params.allPairs.map { [$0.name, $0.value] }
            let want = c.output
            if got == want {
                passed += 1
            } else {
                failed += 1
                let key = "urlencoded-parser.json#\(i)"
                XCTFail("\(key): input \(c.input.debugDescription) got \(got), want \(want)")
            }
        }
        print("[conformance] urlencoded-parser.json: \(passed) passed, \(failed) failed (of \(cases.count))")
        XCTAssertEqual(failed, 0)
    }
}