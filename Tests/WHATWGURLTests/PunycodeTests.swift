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

extension PunycodeTests {
    func testDecodeRoundTrip() {
        // Cross-checked against Python's punycode decoder.
        XCTAssertEqual(PunycodeDecode.decode("9ca"), "é")
        XCTAssertEqual(PunycodeDecode.decode("zca"), "ß")
        XCTAssertEqual(PunycodeDecode.decode("6qq79v"), "你好")
        XCTAssertEqual(PunycodeDecode.decode("n3h"), "☃")
        XCTAssertEqual(PunycodeDecode.decode("fa-hia"), "faß")
        XCTAssertEqual(PunycodeDecode.decode("mgba3gch31f060k"), "نامه\u{200C}ای")
        // Valid multi-code-point decodes.
        XCTAssertEqual(PunycodeDecode.decode("8i7caa"), "ｗｗｗ")
        // Invalid: a non-digit character in the extended section.
        XCTAssertNil(PunycodeDecode.decode("a!"))
        // Invalid: non-ASCII in the basic section.
        XCTAssertNil(PunycodeDecode.decode("é-abc"))
    }
}
