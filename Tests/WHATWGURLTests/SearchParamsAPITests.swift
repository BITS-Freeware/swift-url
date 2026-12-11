import XCTest
@testable import WHATWGURL

/// M5 unit tests: the `SearchParams` type's operations, checked against the
/// WHATWG `URLSearchParams` semantics the WPT suites encode.
final class SearchParamsAPITests: XCTestCase {
    func testConstructorAndToString() {
        XCTAssertEqual(SearchParams().description, "")
        XCTAssertEqual(SearchParams("").description, "")
        XCTAssertEqual(SearchParams("a=b").description, "a=b")
        // A single leading "?" is removed.
        XCTAssertEqual(SearchParams("?a=b").description, "a=b")
        // "??a=b" keeps the second "?" encoded.
        XCTAssertEqual(SearchParams("??a=b").description, "%3Fa=b")
    }

    func testGetGetAllHas() {
        let p = SearchParams("a=b&c=d&a=e")
        XCTAssertEqual(p.get("a"), "b")
        XCTAssertEqual(p.get("c"), "d")
        XCTAssertNil(p.get("e"))
        XCTAssertEqual(p.getAll("a"), ["b", "e"])
        XCTAssertTrue(p.has("a"))
        XCTAssertFalse(p.has("z"))
        // An empty name is valid.
        let p2 = SearchParams("=b&c=d")
        XCTAssertEqual(p2.get(""), "b")
        // A token with no "=" is a name with an empty value.
        let p3 = SearchParams("first=second&third&&")
        XCTAssertEqual(p3.get("first"), "second")
        XCTAssertEqual(p3.get("third"), "")
        XCTAssertNil(p3.get("fourth"))
    }

    func testSetDeduplicates() {
        let p = SearchParams("a=1&b=2&a=3")
        p.set("a", "9")
        XCTAssertEqual(p.description, "a=9&b=2")
        // set on an absent name appends.
        p.set("c", "4")
        XCTAssertEqual(p.description, "a=9&b=2&c=4")
    }

    func testAppendDelete() {
        let p = SearchParams("a=1")
        p.append("b", "2")
        XCTAssertEqual(p.description, "a=1&b=2")
        p.delete("a")
        XCTAssertEqual(p.description, "b=2")
        // delete with a value removes only matching pairs.
        let p2 = SearchParams("a=1&a=2&b=1")
        p2.delete("a", value: "1")
        XCTAssertEqual(p2.description, "a=2&b=1")
    }

    func testCount() {
        let p = SearchParams("a=1&b=2&c=3")
        XCTAssertEqual(p.count, 3)
    }

    func testSort() {
        let p = SearchParams("z=b&a=b&z=a&a=a")
        p.sort()
        XCTAssertEqual(p.description, "a=a&a=b&z=a&z=b")
    }

    func testForEach() {
        let p = SearchParams("a=1&b=2")
        var seen: [String] = []
        p.forEach { name, value in seen.append("\(name)=\(value)") }
        XCTAssertEqual(seen, ["a=1", "b=2"])
    }

    func testURLSync() {
        var url = WebAddress("https://example.com/?a=1&b=2")!
        let p = SearchParams()
        p.sync(to: url)
        XCTAssertEqual(p.get("a"), "1")
        XCTAssertEqual(p.get("b"), "2")
        p.append("c", "3")
        p.apply(to: &url)
        XCTAssertEqual(url.query, "a=1&b=2&c=3")
        XCTAssertEqual(url.href, "https://example.com/?a=1&b=2&c=3")
    }

    func testApplyEmptyClearsQuery() {
        var url = WebAddress("https://example.com/?a=1")!
        let p = SearchParams("a=1")
        p.delete("a")
        p.apply(to: &url)
        XCTAssertNil(url.url.query)
        XCTAssertEqual(url.href, "https://example.com/")
    }

    func testPlusAndPercentDecoding() {
        // A literal "+" decodes to a space; "%2B" stays "+".
        let p = SearchParams("a=b+c&d=%2B")
        XCTAssertEqual(p.get("a"), "b c")
        XCTAssertEqual(p.get("d"), "+")
        // Serialization re-encodes a space as "+".
        XCTAssertEqual(p.description, "a=b+c&d=%2B")
    }

    func testHashable() {
        let a = SearchParams("a=1&b=2")
        let b = SearchParams("a=1&b=2")
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.hashValue, b.hashValue)
    }
}