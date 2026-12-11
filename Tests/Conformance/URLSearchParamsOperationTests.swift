// Conformance: the WHATWG `URLSearchParams` operation cases ported from the
// vendored `urlsearchparams-*.any.js` files (get, getAll, has, append, set,
// delete, size). Each case is a small scenario checked against `SearchParams`.

import Foundation
import XCTest
import WHATWGURL

final class URLSearchParamsOperationTests: XCTestCase {
    func testGetBasics() {
        var p = SearchParams("a=b&c=d")
        XCTAssertEqual(p.get("a"), "b")
        XCTAssertEqual(p.get("c"), "d")
        XCTAssertNil(p.get("e"))
        p = SearchParams("a=b&c=d&a=e")
        XCTAssertEqual(p.get("a"), "b")
        p = SearchParams("=b&c=d")
        XCTAssertEqual(p.get(""), "b")
        p = SearchParams("a=&c=d&a=e")
        XCTAssertEqual(p.get("a"), "")
    }

    func testGetAllBasics() {
        var p = SearchParams("a=b&c=d")
        XCTAssertEqual(p.getAll("a"), ["b"])
        XCTAssertEqual(p.getAll("c"), ["d"])
        XCTAssertEqual(p.getAll("e"), [])
        p = SearchParams("a=b&c=d&a=e")
        XCTAssertEqual(p.getAll("a"), ["b", "e"])
        p = SearchParams("=b&c=d")
        XCTAssertEqual(p.getAll(""), ["b"])
        p = SearchParams("a=&c=d&a=e")
        XCTAssertEqual(p.getAll("a"), ["", "e"])
    }

    func testGetAllMultiples() {
        let p = SearchParams("a=1&a=2&a=3&a")
        XCTAssertTrue(p.has("a"))
        let matches = p.getAll("a")
        XCTAssertEqual(matches.count, 4)
        XCTAssertEqual(matches, ["1", "2", "3", ""])
    }

    func testHasBasics() {
        var p = SearchParams("a=b&c=d")
        XCTAssertTrue(p.has("a"))
        XCTAssertTrue(p.has("c"))
        XCTAssertFalse(p.has("e"))
        p = SearchParams("=b&c=d")
        XCTAssertTrue(p.has(""))
    }

    func testHasFollowingDelete() {
        let p = SearchParams("a=b&c=d&&")
        p.append("first", "1")
        p.append("first", "2")
        XCTAssertTrue(p.has("a"))
        XCTAssertTrue(p.has("c"))
        XCTAssertTrue(p.has("first"))
        XCTAssertFalse(p.has("d"))
        p.delete("first")
        XCTAssertFalse(p.has("first"))
    }

    func testTwoArgumentHas() {
        let p = SearchParams("a=b&a=d&c&e&")
        XCTAssertTrue(p.has("a", "b"))
        XCTAssertFalse(p.has("a", "c"))
        XCTAssertTrue(p.has("a", "d"))
        XCTAssertTrue(p.has("e", ""))
    }

    func testSetBasics() {
        var p = SearchParams("a=b&c=d")
        p.set("a", "B")
        XCTAssertEqual(p.description, "a=B&c=d")
        p = SearchParams("a=b&c=d&a=e")
        p.set("a", "B")
        XCTAssertEqual(p.description, "a=B&c=d")
        p.set("e", "f")
        XCTAssertEqual(p.description, "a=B&c=d&e=f")
    }

    func testDeleteBasics() {
        var p = SearchParams("a=b&c=d")
        p.delete("a")
        XCTAssertEqual(p.description, "c=d")
        p = SearchParams("a=a&b=b&a=a&c=c")
        p.delete("a")
        XCTAssertEqual(p.description, "b=b&c=c")
        p = SearchParams("a=a&=&b=b&c=c")
        p.delete("")
        XCTAssertEqual(p.description, "a=a&b=b&c=c")
    }

    func testDeletingAppendedMultiple() {
        let p = SearchParams()
        p.append("first", "1")
        XCTAssertTrue(p.has("first"))
        XCTAssertEqual(p.get("first"), "1")
        p.delete("first")
        XCTAssertFalse(p.has("first"))
        p.append("first", "1")
        p.append("first", "10")
        p.delete("first")
        XCTAssertFalse(p.has("first"))
    }

    func testSize() {
        let p = SearchParams("a=b&c=d")
        XCTAssertEqual(p.count, 2)
        p.append("e", "f")
        XCTAssertEqual(p.count, 3)
        p.delete("a")
        XCTAssertEqual(p.count, 2)
    }
}
