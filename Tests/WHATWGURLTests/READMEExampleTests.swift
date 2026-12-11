// Verifies the README's API examples against the real API, so the guide
// cannot drift from the code (M7: "examples verified against the real API
// by a test").

import XCTest
@testable import WHATWGURL

final class READMEExampleTests: XCTestCase {
    func testParsingAndSerialization() {
        let url = WebAddress("https://example.com/path?q=1#frag")!
        XCTAssertEqual(url.href, "https://example.com/path?q=1#frag")
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.hostname, "example.com")
        XCTAssertEqual(url.pathname, "/path")
        XCTAssertEqual(url.search, "?q=1")
        XCTAssertEqual(url.hash, "#frag")
        XCTAssertEqual(url.origin, "https://example.com")
    }

    func testRelativeResolution() {
        let base = WebAddress("https://example.com/a/b/")!
        let url = WebAddress("../c", base: base)!
        XCTAssertEqual(url.href, "https://example.com/a/c")
    }

    func testInvalidReturnsNil() {
        XCTAssertNil(WebAddress("http://"))
        XCTAssertNil(WebAddress("not a url"))
    }

    func testSetters() {
        var url = WebAddress("https://example.com/path")!
        url.setPathname("/new")
        XCTAssertEqual(url.href, "https://example.com/new")
        url.setProtocol("http")
        XCTAssertEqual(url.scheme, "http")
        url.setHostname("example.org")
        XCTAssertEqual(url.hostname, "example.org")
    }

    func testSearchParams() {
        let params = SearchParams("a=1&b=2&a=3")
        XCTAssertEqual(params.get("a"), "1")
        XCTAssertEqual(params.getAll("a"), ["1", "3"])
        params.set("a", "9")
        XCTAssertEqual(params.description, "a=9&b=2")
    }

    func testCodable() throws {
        let url = WebAddress("https://example.com/x")!
        let data = try JSONEncoder().encode(url)
        let decoded = try JSONDecoder().decode(WebAddress.self, from: data)
        XCTAssertEqual(decoded.href, "https://example.com/x")
    }

    func testFoundationConversion() {
        let url = WebAddress("https://example.com/y")!
        let foundation = url.foundationURL
        XCTAssertEqual(foundation?.absoluteString, "https://example.com/y")
        let round = WebAddress(foundationURL: foundation!)
        XCTAssertEqual(round?.href, "https://example.com/y")
    }
}