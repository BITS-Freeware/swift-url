// Conformance: setters_tests.json (the URL Standard's URLUtils setters).
//
// Each entry under an attribute key is `{href, new_value, expected}`: parse
// `href`, apply the setter for that attribute with `new_value`, and compare
// the serialized `href` (and any other listed expected components) against
// `expected`.
//
// M4: the setters re-parse with the relevant state override; this suite checks
// them against the vendored WPT file.

import Foundation
import XCTest
import WHATWGURL

private struct SetterCase: Decodable {
    let href: String
    let newValue: String
    let expected: Expected

    struct Expected: Decodable {
        let href: String?
        let protocolString: String?
        let username: String?
        let password: String?
        let host: String?
        let hostname: String?
        let port: String?
        let pathname: String?
        let search: String?
        let hash: String?

        enum CodingKeys: String, CodingKey {
            case href
            case protocolString = "protocol"
            case username, password, host, hostname, port, pathname, search, hash
        }
    }

    enum CodingKeys: String, CodingKey {
        case href
        case newValue = "new_value"
        case expected
    }
}

private struct SettersFile: Decodable {
    let protocol_: [SetterCase]
    let username: [SetterCase]
    let password: [SetterCase]
    let host: [SetterCase]
    let hostname: [SetterCase]
    let port: [SetterCase]
    let pathname: [SetterCase]
    let search: [SetterCase]
    let hash: [SetterCase]
    let href: [SetterCase]

    enum CodingKeys: String, CodingKey {
        case protocol_ = "protocol"
        case username, password, host, hostname, port, pathname, search, hash, href
    }
}

final class SetterTests: XCTestCase {
    func testSetters() throws {
        guard let url = Conformance.wptURL("setters_tests.json") else {
            throw Conformance.HarnessError.missingResource("setters_tests.json")
        }
        let data = try Data(contentsOf: url)
        let file = try JSONDecoder().decode(SettersFile.self, from: data)
        let expected = try Conformance.loadExpectedFailures()

        var results: [Conformance.CaseResult] = []

        func run(_ attr: String, _ cases: [SetterCase], _ apply: (inout WebAddress, String) -> Void) {
            for (i, c) in cases.enumerated() {
                let key = "setters_tests.json#\(attr)#\(i)"
                guard var u = WebAddress(c.href) else {
                    results.append(.init(key: key, passed: false, detail: "could not parse base \(c.href)"))
                    continue
                }
                apply(&u, c.newValue)
                let got = u.href
                var passed = got == c.expected.href
                var detail = passed ? "ok" : "got \(got.debugDescription), want \(c.expected.href!.debugDescription)"
                // Check the other expected components when present.
                if passed, let e = c.expected.protocolString {
                    if u.protocolString != e { passed = false; detail = "protocol got \(u.protocolString), want \(e)" }
                }
                if passed, let e = c.expected.username, u.username != e {
                    passed = false; detail = "username got \(u.username), want \(e)"
                }
                if passed, let e = c.expected.password, u.password != e {
                    passed = false; detail = "password got \(u.password), want \(e)"
                }
                if passed, let e = c.expected.host, u.host != e {
                    passed = false; detail = "host got \(u.host), want \(e)"
                }
                if passed, let e = c.expected.hostname, u.hostname != e {
                    passed = false; detail = "hostname got \(u.hostname), want \(e)"
                }
                if passed, let e = c.expected.port, u.port != e {
                    passed = false; detail = "port got \(u.port), want \(e)"
                }
                if passed, let e = c.expected.pathname, u.pathname != e {
                    passed = false; detail = "pathname got \(u.pathname), want \(e)"
                }
                if passed, let e = c.expected.search, u.search != e {
                    passed = false; detail = "search got \(u.search), want \(e)"
                }
                if passed, let e = c.expected.hash, u.hash != e {
                    passed = false; detail = "hash got \(u.hash), want \(e)"
                }
                results.append(.init(key: key, passed: passed, detail: detail))
            }
        }

        run("protocol", file.protocol_) { $0.setProtocol($1) }
        run("username", file.username) { $0.setUsername($1) }
        run("password", file.password) { $0.setPassword($1) }
        run("host", file.host) { $0.setHost($1) }
        run("hostname", file.hostname) { $0.setHostname($1) }
        run("port", file.port) { $0.setPort($1) }
        run("pathname", file.pathname) { $0.setPathname($1) }
        run("search", file.search) { $0.setSearch($1) }
        run("hash", file.hash) { $0.setHash($1) }
        run("href", file.href) { $0 = WebAddress($1) ?? $0 }

        runSuite("setters_tests.json", expected: expected, cases: results)
    }
}