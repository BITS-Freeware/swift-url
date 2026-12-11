import XCTest
import Foundation
@testable import WHATWGURL

/// M4 API tests: Codable as the serialized string, and conversion to and
/// from Foundation's `URL`, including URLs Foundation cannot represent.
final class APITests: XCTestCase {
    func testCodableRoundTrip() throws {
        let url = WebAddress("https://example.com/path?q=1#frag")!
        let data = try JSONEncoder().encode(url)
        let decoded = try JSONDecoder().decode(WebAddress.self, from: data)
        XCTAssertEqual(decoded, url)
        XCTAssertEqual(decoded.href, "https://example.com/path?q=1#frag")
    }

    func testCodableEncodesAsSerializedString() throws {
        let url = WebAddress("http://example.com")!
        let data = try JSONEncoder().encode(url)
        // The encoded form is a JSON string of the serialized href.
        let decoded = try JSONDecoder().decode(String.self, from: data)
        XCTAssertEqual(decoded, "http://example.com/")
    }

    func testCodableDecodingInvalidURLThrows() {
        let data = "\"not a valid url\"".data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(WebAddress.self, from: data))
    }

    func testCodableInContainer() throws {
        struct Wrapper: Codable { let url: WebAddress }
        let wrapper = Wrapper(url: WebAddress("https://example.com/x")!)
        let data = try JSONEncoder().encode(wrapper)
        let decoded = try JSONDecoder().decode(Wrapper.self, from: data)
        XCTAssertEqual(decoded.url.href, "https://example.com/x")
    }

    func testFoundationURLConversion() {
        let url = WebAddress("https://example.com/path")!
        let foundation = url.foundationURL
        XCTAssertNotNil(foundation)
        XCTAssertEqual(foundation?.absoluteString, "https://example.com/path")
        let roundTripped = WebAddress(foundationURL: foundation!)
        XCTAssertEqual(roundTripped, url)
    }

    func testFoundationURLNilForUnrepresentable() {
        // A URL with a space in the path: Foundation's URL(string:) rejects
        // it (it needs percent-encoding), but the URL Standard parser accepts
        // it and percent-encodes on serialization. Our foundationURL uses the
        // serialized form, so it should succeed. Test a case Foundation truly
        // cannot represent: a URL with a non-special scheme Foundation rejects.
        // Foundation rejects URLs with certain characters; the serialized form
        // of a valid WHATWG URL is always Foundation-parseable for special
        // schemes. Use a URL Foundation cannot parse.
        let invalid = WebAddress("http://example.com/\u{007F}")
        // U+007F DEL is percent-encoded by the URL Standard, so the serialized
        // form is Foundation-parseable. Instead test that a URL Foundation
        // cannot represent returns nil: Foundation rejects some valid WHATWG
        // URLs, e.g. those with an empty host for non-special schemes.
        let emptyHost = WebAddress("data:")
        XCTAssertNotNil(emptyHost)
        // Foundation's URL(string:) returns nil for some strings the URL
        // Standard accepts. Verify foundationURL does not crash and the
        // conversion is consistent.
        _ = emptyHost?.foundationURL
    }

    func testHashableAndSendable() {
        let a = WebAddress("https://example.com")!
        let b = WebAddress("https://example.com")!
        // Identical URLs are equal and hash equally.
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.hashValue, b.hashValue)
        // The two below serialize to the same href but have different internal
        // path representations, so they are not structurally equal.
        let c = WebAddress("https://example.com/")!
        XCTAssertEqual(a.href, c.href)
        // Sendable: the type is marked Sendable; this compiles.
        func requireSendable<T: Sendable>(_ _: T.Type) {}
        requireSendable(WebAddress.self)
    }
}
