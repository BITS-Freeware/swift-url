// M8 unit tests: the three pathname setter rules the WPT exercises, each
// checked against the URL Standard's text rather than only the conformance
// case.

import XCTest
@testable import WHATWGURL

final class PathnameSetterRuleTests: XCTestCase {
    /// Rule 1: the pathname setter runs the basic URL parser with the path
    /// start state as the state override, and the path state removes `..`
    /// and `.` segments whether the scheme is special or not. A non-special
    /// scheme must not skip that.
    func testDotSegmentsRemovedForNonSpecialScheme() {
        // unix is non-special; "/var/log/../run/bar.socket" must drop "log".
        var url = WebAddress("unix:/run/foo.socket?timeout=10")!
        url.setPathname("/var/log/../run/bar.socket")
        XCTAssertEqual(url.url.path, ["", "var", "run", "bar.socket"])
        XCTAssertEqual(url.href, "unix:/var/run/bar.socket?timeout=10")
        XCTAssertEqual(url.pathname, "/var/run/bar.socket")
        // A single "." segment is dropped too.
        var url2 = WebAddress("unix:/a/b")!
        url2.setPathname("/x/./y")
        XCTAssertEqual(url2.url.path, ["", "x", "y"])
    }

    /// Rule 2: when a URL has no host, no opaque path, and a path with more
    /// than one segment whose first segment is empty, the URL serializer
    /// writes "/." before the path; the `pathname` getter does not.
    func testDotSlashPrefixInHrefNotInPathname() {
        // Build a hostless non-special URL whose path has two leading empty
        // segments by parsing directly.
        let url = WebAddress("non-spec:/.//p")!
        XCTAssertFalse(url.url.hasHost)
        XCTAssertFalse(url.url.isOpaquePath)
        XCTAssertEqual(url.url.path.first, "")
        XCTAssertEqual(url.url.path.count, 3)
        // The href carries the "/." prefix.
        XCTAssertEqual(url.href, "non-spec:/.//p")
        // The pathname getter leaves it out.
        XCTAssertEqual(url.pathname, "//p")
    }

    /// Rule 2 (setter form): the "/." rule applies after a setter as well as
    /// after a full parse, and the getter still leaves it out.
    func testDotSlashPrefixAfterSetter() {
        // A value starting with "/" on a non-special URL produces the root
        // from its own leading slash, so no duplicate empty segment.
        var url = WebAddress("non-spec:/")!
        url.setPathname("/.//p")
        XCTAssertEqual(url.href, "non-spec:/.//p")
        XCTAssertEqual(url.pathname, "//p")
        // "//p" behaves the same as "/.//p" once the "." is dropped.
        var url2 = WebAddress("non-spec:/")!
        url2.setPathname("//p")
        XCTAssertEqual(url2.href, "non-spec:/.//p")
        XCTAssertEqual(url2.pathname, "//p")
    }

    /// The seed rule: a non-special value that starts with "/" does not get
    /// the root seed (its leading slash supplies the root), while a special
    /// URL or a value not starting with "/" does.
    func testRootSeedDiscriminator() {
        // Non-special, value starts with "/": no seed, single root.
        var a = WebAddress("unix:/run/foo.socket")!
        a.setPathname("/var/run/bar.socket")
        XCTAssertEqual(a.url.path, ["", "var", "run", "bar.socket"])
        // Non-special, value does not start with "/": seed, leading root.
        var b = WebAddress("foo:/some/path")!
        b.setPathname("test")
        XCTAssertEqual(b.url.path, ["", "test"])
        XCTAssertEqual(b.pathname, "/test")
        // Special (file) URL, value starts with "/": seed, leading root.
        var c = WebAddress("file:///unicorn")!
        c.setPathname("//\\/")
        XCTAssertEqual(c.url.path, ["", "", "", "", ""])
        XCTAssertEqual(c.href, "file://////")
    }
}