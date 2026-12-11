// Tests for FormURLEncoded (application/x-www-form-urlencoded), per the URL
// Standard's serializer and parser. M2 (T1) needs the serializer; M5 builds
// the full SearchParams type on top.

import XCTest
@testable import WHATWGURL

final class SearchParamsTests: XCTestCase {
    func testSerializeEmpty() {
        XCTAssertEqual(FormURLEncoded.serialize([]), "")
    }

    func testSerializeSinglePair() {
        XCTAssertEqual(FormURLEncoded.serialize([("qux", "")]), "qux=")
    }

    func testSerializeSpaceBecomesPlus() {
        // The form-urlencoded set encodes U+0020 (space) as U+002B (+).
        XCTAssertEqual(FormURLEncoded.serialize([("a b", "c d")]), "a+b=c+d")
    }

    func testSerializePercentEncodesSpecials() {
        // & = % + are in the form-urlencoded set.
        XCTAssertEqual(FormURLEncoded.serialize([("a&b", "c=d")]), "a%26b=c%3Dd")
    }

    func testSearchParamsOfQuery() {
        // "qux" (no "=") serializes to "qux=".
        XCTAssertEqual(FormURLEncoded.searchParams(ofQuery: "qux"), "qux=")
        XCTAssertEqual(FormURLEncoded.searchParams(ofQuery: "a=b&c=d"), "a=b&c=d")
        // "?a=b" as a raw query: the leading "?" is part of the query text.
        XCTAssertEqual(FormURLEncoded.searchParams(ofQuery: "?a=b"), "%3Fa=b")
    }

    func testParseQuerySplitsOnAmpersandAndFirstEquals() {
        let pairs = FormURLEncoded.parseQuery("a=b&c=d&e")
        XCTAssertEqual(pairs.count, 3)
        XCTAssertEqual(pairs[0].name, "a")
        XCTAssertEqual(pairs[0].value, "b")
        XCTAssertEqual(pairs[1].name, "c")
        XCTAssertEqual(pairs[1].value, "d")
        XCTAssertEqual(pairs[2].name, "e")
        XCTAssertEqual(pairs[2].value, "")
    }

    func testDecodeComponentPlusBeforePercent() {
        // A literal "+" becomes a space; "%2B" stays "+".
        XCTAssertEqual(FormURLEncoded.decodeComponent("a+b"), "a b")
        XCTAssertEqual(FormURLEncoded.decodeComponent("a%2Bb"), "a+b")
    }

    func testDecodeComponentPercent() {
        XCTAssertEqual(FormURLEncoded.decodeComponent("a%26b"), "a&b")
        XCTAssertEqual(FormURLEncoded.decodeComponent("%C3%A9"), "é")
    }
}
