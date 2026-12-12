// WebAddress — the main type of swift-url.
//
// A WHATWG URL, value-typed. Parsing follows the URL Standard's basic URL
// parser; serialization follows the URL serializer. This file holds the type
// and its public component accessors. The parser and serializer live in their
// own files (Parser.swift, Serializer.swift) so each stays small.
//
// The type holds the internal structured form (`ParsedURL`) and exposes the
// WHATWG component accessors, each of which serializes from that form. The
// public shape is final so the conformance harness and later milestones build
// on it without churn.

import Foundation

/// A parsed WHATWG URL. Value type, `Hashable`, `Codable` (as the serialized
/// string), `Sendable`. Never uses Foundation's `URL` for parsing.
public struct WebAddress: Hashable, Sendable, Codable {
    /// The internal structured form. Internal so the public API is the
    /// serialized accessors below.
    var url: ParsedURL

    // MARK: Parsing

    /// Parse `input` against an optional `base`, per the URL Standard.
    /// Returns `nil` when the input is invalid.
    public init?(_ input: String, base: WebAddress? = nil) {
        let result = Parser.parseInternal(input, base: base)
        guard let url = result.url else { return nil }
        self.url = url
    }

    /// Internal: wrap an already-parsed `ParsedURL`.
    init(url: ParsedURL) {
        self.url = url
    }

    /// Parse `input` against an optional `base`, reporting the validation
    /// error name alongside the result. `url` is `nil` on failure; `error`
    /// is `nil` on success.
    public static func parse(_ input: String, base: WebAddress? = nil)
        -> (url: WebAddress?, error: String?)
    {
        let r = Parser.parse(input, base: base)
        return (r.url, r.error)
    }

    // MARK: Serialization

    /// The serialized URL (the `href`).
    public var href: String {
        Serializer.serialize(url)
    }

    /// The origin, per the URL Standard's origin rules.
    public var origin: String {
        Serializer.origin(url)
    }

    // MARK: Component accessors (URLUtils members)

    /// The scheme, without the trailing colon (e.g. `"http"`).
    public var scheme: String { url.scheme }
    /// The username, as stored (percent-encoded).
    public var username: String { url.username }
    /// The password, as stored (percent-encoded).
    public var password: String { url.password }
    /// The host with the port (the WHATWG `host` accessor: host, then `:`
    /// and the port when the port is not the scheme's default).
    public var host: String {
        let h = Serializer.host(url)
        let p = Serializer.port(url)
        return p.isEmpty ? h : h + ":" + p
    }
    /// The host only (the WHATWG `hostname` accessor; IPv6 in brackets).
    public var hostname: String { Serializer.host(url) }
    /// The port as a string; empty when the port is the scheme's default.
    public var port: String { Serializer.port(url) }
    /// The path (the WHATWG `pathname` accessor; leading `/` for special
    /// URLs).
    public var pathname: String { Serializer.path(url) }
    /// The query, without the leading `?`; empty when there is no query.
    public var query: String { url.query ?? "" }
    /// The query with its leading `?`; empty string when there is no query.
    public var search: String {
        guard let q = url.query, !q.isEmpty else { return "" }
        return "?" + q
    }
    /// The fragment, without the leading `#`; empty when there is none.
    public var fragment: String { url.fragment ?? "" }
    /// The fragment with its leading `#`; empty string when there is none.
    public var hash: String {
        guard let f = url.fragment, !f.isEmpty else { return "" }
        return "#" + f
    }
    /// True for the special schemes (http, https, ftp, file, ws, wss).
    public var isSpecial: Bool { url.isSpecial }
    /// True when the scheme is `file`.
    public var isFile: Bool { url.isFile }
    /// The scheme with its trailing colon (e.g. `"http:"`). Named
    /// `protocolString` because `protocol` is a Swift keyword.
    public var protocolString: String { url.scheme + ":" }

    // MARK: Codable (as the serialized string)

    public init(from decoder: any Decoder) throws {
        // The URL is encoded as a single JSON string (the serialized href).
        let string = try decoder.singleValueContainer().decode(String.self)
        guard let parsed = WebAddress(string) else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(codingPath: decoder.codingPath,
                                      debugDescription: "invalid URL: \(string)"))
        }
        self = parsed
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(href)
    }

    // MARK: Foundation URL conversion

    /// Convert to Foundation's `URL`. Returns `nil` for URLs Foundation
    /// cannot represent (for example, a URL with a non-special scheme that
    /// Foundation rejects, or one whose serialized form Foundation cannot
    /// parse).
    public var foundationURL: URL? {
        URL(string: href)
    }

    /// Create from Foundation's `URL`, re-parsing its serialized form with
    /// the URL Standard. Returns `nil` when the URL's serialized form does
    /// not parse.
    public init?(foundationURL: URL) {
        self.init(foundationURL.absoluteString)
    }

    // MARK: Setters (URLUtils members)
    //
    // Each setter follows the URL Standard's setter steps: it re-parses the
    // given value with the relevant state override, mutating the URL in
    // place. A value that fails to parse leaves the URL unchanged.

    /// Set the scheme (the WHATWG `protocol` setter). The given value is
    /// parsed as a scheme followed by `:`; an empty or invalid value leaves
    /// the URL unchanged.
    public mutating func setProtocol(_ newValue: String) {
        // The protocol setter basic-URL-parses `value + ":"` with the scheme
        // start state as the state override. A failure leaves the URL alone.
        var copy = url
        let error = Parser.parseSetter(newValue + ":", state: .schemeStart, url: &copy)
        // The scheme state resets the URL when it sees an explicit scheme;
        // that is exactly what the protocol setter wants. But a scheme that
        // does not end with ":" (no colon in the value) must not reset. The
        // parseSetter call appends ":", so a successful parse means the value
        // was a valid scheme.
        if error == nil {
            url = copy
        }
    }

    /// Set the username (the WHATWG `username` setter).
    public mutating func setUsername(_ newValue: String) {
        guard canHaveUsernamePasswordPort else { return }
        url.username = PercentEncode.encode(newValue, using: .userInfo)
    }

    /// Set the password (the WHATWG `password` setter).
    public mutating func setPassword(_ newValue: String) {
        guard canHaveUsernamePasswordPort else { return }
        url.password = PercentEncode.encode(newValue, using: .userInfo)
    }

    /// Set the host (the WHATWG `host` setter). A value with an opaque path
    /// leaves the URL unchanged.
    public mutating func setHost(_ newValue: String) {
        guard !url.isOpaquePath else { return }
        var copy = url
        let error = Parser.parseSetter(newValue, state: .host, url: &copy)
        if error == nil { url = copy }
    }

    /// Set the hostname (the WHATWG `hostname` setter).
    public mutating func setHostname(_ newValue: String) {
        guard !url.isOpaquePath else { return }
        var copy = url
        let error = Parser.parseSetter(newValue, state: .hostname, url: &copy)
        if error == nil { url = copy }
    }

    /// Set the port (the WHATWG `port` setter). The empty string clears the
    /// port; an invalid port leaves the URL unchanged.
    public mutating func setPort(_ newValue: String) {
        guard canHaveUsernamePasswordPort else { return }
        if newValue.isEmpty {
            url.port = nil
            return
        }
        var copy = url
        let error = Parser.parseSetter(newValue, state: .hostPort, url: &copy)
        if error == nil { url = copy }
    }

    /// Set the path (the WHATWG `pathname` setter). An opaque path leaves the
    /// URL unchanged.
    public mutating func setPathname(_ newValue: String) {
        guard !url.isOpaquePath else { return }
        // The spec empties the path, then re-parses with path start state.
        // The path start state consumes a leading "/" for a special URL but
        // re-reads the first code point for a non-special URL, so a
        // non-special value that starts with "/" already produces the root
        // from its own leading slash. Seeding ["""] for that case would add
        // a duplicate empty segment (WPT pathname#8/25/27). For a special
        // URL, or a non-special value that does not start with "/", the seed
        // supplies the root so the serialized path begins with "/" (WPT
        // pathname#6/7/18/19/22-24).
        url.path = (url.isSpecial || !newValue.hasPrefix("/")) ? [""] : []
        var copy = url
        let error = Parser.parseSetter(newValue, state: .pathStart, url: &copy)
        if error == nil { url = copy }
    }

    /// Set the search (the WHATWG `search` setter). The empty string clears
    /// the query.
    public mutating func setSearch(_ newValue: String) {
        if newValue.isEmpty {
            url.query = nil
            return
        }
        var input = newValue
        if input.hasPrefix("?") { input.removeFirst() }
        url.query = ""
        var copy = url
        let error = Parser.parseSetter(input, state: .query, url: &copy)
        if error == nil { url = copy }
    }

    /// Set the fragment (the WHATWG `hash` setter). The empty string clears
    /// the fragment.
    public mutating func setHash(_ newValue: String) {
        if newValue.isEmpty {
            url.fragment = nil
            return
        }
        var input = newValue
        if input.hasPrefix("#") { input.removeFirst() }
        url.fragment = ""
        var copy = url
        let error = Parser.parseSetter(input, state: .fragment, url: &copy)
        if error == nil { url = copy }
    }

    /// A URL cannot have a username/password/port when its host is null or
    /// the empty string, or its scheme is `file`.
    private var canHaveUsernamePasswordPort: Bool {
        if url.isFile { return false }
        if !url.hasHost { return false }
        if case .empty = url.host { return false }
        return true
    }
}
