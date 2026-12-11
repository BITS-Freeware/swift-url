import XCTest
@testable import WHATWGURL

final class PunycodeTests: XCTestCase {
    func testKnownLabels() {
        // Cross-checked against RFC 3492 / Python punycode.
        XCTAssertEqual(Punycode.encode("é"), "9ca")
        XCTAssertEqual(Punycode.encode("ß"), "zca")
        XCTAssertEqual(Punycode.encode("你好"), "6qq79v")
        XCTAssertEqual(Punycode.encode("☃"), "n3h")
        XCTAssertEqual(Punycode.encode("faß"), "fa-hia")
        XCTAssertEqual(Punycode.encode("a"), "a-")
    }
}
