// The basic URL parser, per the URL Standard's state machine.
//
// The parser walks the input character by character, transitioning between
// states exactly as the standard defines. Each state is a small block in the
// main loop; the host, path, and query sub-operations are separate functions.
//
// M2: full state machine for schemes, special schemes, credentials, hosts
// (IPv4, IPv6, domain, opaque), paths with `.`/`..` segments, Windows drive
// letters for `file:`, queries, fragments, and base URLs. IDNA (ToASCII) for
// non-ASCII domains is M3; until then non-ASCII domains in special URLs
// return nil.

import Foundation

// MARK: - Parsed URL (internal)

/// The internal representation of a parsed URL, before wrapping in
/// `WebAddress`. Held by the parser and serializer.
struct ParsedURL: Sendable, Hashable {
    var scheme: String = ""
    var isSpecial: Bool = false
    var isFile: Bool = false
    var isCannotBeABase: Bool = false
    var username: String = ""
    var password: String = ""
    var host: HostValue = .empty
    var port: Int? = nil
    var path: [String] = []
    var query: String? = nil
    var fragment: String? = nil

    /// True when the URL has a host (present, possibly empty). Set by the
    /// parser when `//` is seen (authority/host states) or when the file
    /// state sets the host to the empty string. The serializer uses this to
    /// decide whether to emit `//` (host non-null) or not (host missing).
    var hasHost: Bool = false

    /// True when the path is a URL path segment (opaque), not a list. An
    /// opaque path serializes as the segment itself with no leading `/` and
    /// no `/`-joining. Set by the opaque path state.
    var isOpaquePath: Bool = false

    /// "Shorten" the path (URL Standard): remove the last item, if any. Used
    /// by the relative state to drop the base's last segment and by `..`
    /// segments.
    mutating func shortenPath() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }
}

/// The host of a parsed URL.
enum HostValue: Sendable, Hashable {
    case empty
    case ipv4(Int)
    case ipv6([UInt16])
    case domain(String)
}


    /// True when `s` is a Windows drive letter: exactly two code points,
    /// the first an ASCII alpha and the second ":" or "|".
    private func isWindowsDriveLetter(_ s: String) -> Bool {
        guard s.count == 2 else { return false }
        let chars = Array(s)
        return chars[0].isASCIILetter && (chars[1] == ":" || chars[1] == "|")
    }

private func isNormalizedWindowsDriveLetter(_ s: String) -> Bool {
    guard s.count >= 2 else { return false }
    let chars = Array(s)
    return chars[0].isASCIILetter && chars[1] == ":"
}

/// True when any path segment is a normalized Windows drive letter.
private func pathHasDriveLetter(_ path: [String]) -> Bool {
    path.contains { isNormalizedWindowsDriveLetter($0) }
}

/// The index of the last ":" in `s` that is outside square brackets, or
/// nil when there is none. IPv6 hosts keep their ":" inside brackets.
private func lastColonOutsideBrackets(_ s: String) -> String.Index? {
    var inside = false
    var last: String.Index?
    var idx = s.startIndex
    while idx < s.endIndex {
        let ch = s[idx]
        if ch == "[" { inside = true }
        if ch == "]" { inside = false }
        if ch == ":" && !inside { last = idx }
        idx = s.index(after: idx)
    }
    return last
}

private func startsWithWindowsDriveLetter(_ s: String) -> Bool {
    guard s.count >= 2 else { return false }
    let chars = Array(s)
    if !(chars[0].isASCIILetter && (chars[1] == ":" || chars[1] == "|")) { return false }
    if s.count == 2 { return true }
    return chars[2] == "/" || chars[2] == "\\" || chars[2] == "?" || chars[2] == "#"
}

// MARK: - Parser states

enum ParserState: Sendable {
    case schemeStart
    case scheme
    case noScheme
    case specialRelativeOrAuthority
    case authority
    case host
    case hostname
    case hostPortStart
    case hostPort
    case pathOrAuthority
    case opaquePath
    case pathStart
    case path
    case specialAuthoritySlashes
    case specialAuthorityIgnoreSlashes
    case file
    case fileSlash
    case fileHost
    case relativeSlash
    case relative
    case query
    case fragment
}

// MARK: - Parser

enum Parser {
    /// Parse `input` against an optional `base`.
    /// Returns `(url, error)`: `url` is `nil` on failure, `error` is the
    /// validation error name or `nil` on success.
    static func parse(_ input: String, base: WebAddress?)
        -> (url: WebAddress?, error: String?)
    {
        let result = parseInternal(input, base: base)
        if let url = result.url {
            return (WebAddress(url: url), nil)
        }
        return (nil, result.error)
    }

    /// The setter form of the basic URL parser: parse `input` with `state`
    /// as the state override, mutating `url` in place. Returns the error name
    /// on failure; `url` is left unchanged on failure.
    static func parseSetter(
        _ input: String,
        state: ParserState,
        url: inout ParsedURL
    ) -> String? {
        var optional: ParsedURL? = url
        let error = parseInternal(input, base: nil, stateOverride: state, into: &optional, allowFailure: false)
        if let result = optional {
            url = result
        }
        return error
    }

    /// Parse and return the internal `ParsedURL` directly.
    static func parseInternal(_ input: String, base: WebAddress?)
        -> (url: ParsedURL?, error: String?)
    {
        var result: ParsedURL? = nil
        let error = parseInternal(input, base: base, stateOverride: nil, into: &result, allowFailure: true)
        return (result, error)
    }

    /// Parse with an optional state override, modifying `into` in place (the
    /// URL Standard's setter form of the basic URL parser). Returns the error
    /// name on failure; `into` is left unchanged on failure only where the
    /// spec leaves it unchanged (the setters mostly mutate in place). When
    /// `allowFailure` is false (the setter form) a parse failure leaves `into`
    /// unchanged and returns the error; the plain form passes true and returns
    /// the result.
    static func parseInternal(
        _ input: String,
        base: WebAddress?,
        stateOverride: ParserState?,
        into url0: inout ParsedURL?,
        allowFailure: Bool = false
    ) -> String? {
        // Use the base URL's internal form directly.
        let baseParsed: ParsedURL? = base?.url

        // Remove all tab (0x09), LF (0x0A) and CR (0x0D) from the input.
        // The strip must run per Unicode scalar: "\r\n" is one grapheme
        // cluster in Swift, so a Character-level comparison would keep the
        // whole cluster and leave a stray CR/LF in the buffer (WPT
        // protocol#29, host#65).
        var scalars = Array(input.unicodeScalars)
        scalars.removeAll { $0 == "\t" || $0 == "\n" || $0 == "\r" }
        var chars = String(String.UnicodeScalarView(scalars)).map { $0 }
        // Remove the leading and trailing C0 control or space from input.
        // Only for the plain (return) form: the setter form processes the
        // value as given (the spec's basic URL parser only strips tab/LF/CR;
        // the C0/space trim is part of the URL record's href handling).
        if stateOverride == nil {
            while let f = chars.first, isC0ControlOrSpace(f) { chars.removeFirst() }
            while let l = chars.last, isC0ControlOrSpace(l) { chars.removeLast() }
        }

        // The setter form (state override + in-place `url0`) mutates the URL
        // that was passed in; the plain form starts from a fresh URL and
        // returns it. When `url0` is provided it already holds the base's
        // components (the setters copy them in), so do not reset it.
        let isInPlace = (url0 != nil)
        var url: ParsedURL = url0 ?? ParsedURL()
        var state: ParserState = stateOverride ?? .schemeStart
        var pointer = 0
        var buffer = ""
        var bufferHasForbiddenHost = false
        var insideBrackets = false
        var atSignSeen = false
        // The spec's passwordTokenSeen persists across "@" signs: once the
        // first ":" has been seen in the userinfo, every later code point
        // (including a "%40" from an earlier "@") goes to the password.
        var passwordTokenSeen = false
        // Where the current authority/host buffer starts in `chars`, so the
        // authority state can re-process it through the host state (the
        // URL Standard's "decrease pointer by buffer's code point length
        // + 1").
        var bufferStart = 0

        func c() -> Character? { pointer < chars.count ? chars[pointer] : nil }
        func advance() { pointer += 1 }

        // Copy the base URL's components. Only for the plain (return) form;
        // the in-place setter form already holds them in `url`.
        if !isInPlace, let b = baseParsed {
            url.scheme = b.scheme
            url.isSpecial = b.isSpecial
            url.isFile = b.isFile
            url.username = b.username
            url.password = b.password
            url.host = b.host
            url.hasHost = b.hasHost
            url.port = b.port
            url.path = b.path
            url.isOpaquePath = b.isOpaquePath
            url.query = b.query
            url.fragment = nil
        }

        // If input is empty and base is present, copy the base and return.
        // (With a state override the input is a component value, not a full
        // URL, so an empty value is processed by the state, not short-circuited
        // here; e.g. the host setter with "" clears the host.)
        if chars.isEmpty && baseParsed != nil && stateOverride == nil {
            if allowFailure || isInPlace {
                url0 = url
            }
            return nil
        }
        if chars.isEmpty && stateOverride == nil && baseParsed == nil {
            return "empty-input"
        }

        func flushPathSegment(c: Character?) {
            // Path state segment flush, per the URL Standard. `c` is the code
            // point that ended the segment (nil at EOF). The buffer holds the
            // segment text; the standard compares the percent-DECODED buffer
            // against "." and "..".
            //
            // For special URLs the segment is percent-encoded with the path
            // set; for non-special (opaque) paths it is copied verbatim.
            let raw = buffer
            let decoded = PercentEncode.decode(raw)
            buffer = ""
            let isSlash = c == "/" || (url.isSpecial && c == "\\")
            if decoded == "." {
                // A single-dot segment: dropped, but if c is not a slash it
                // still ends the segment, so append the empty string.
                if !isSlash { url.path.append("") }
                return
            }
            if decoded == ".." {
                // A double-dot segment: shorten the path. If c is not a
                // slash, append the empty string (so /usr/.. gives /).
                shortenPath()
                if !isSlash { url.path.append("") }
                return
            }
            // A normal segment. For a file URL whose path holds only the
            // root (empty or the seeded ""), a Windows drive letter in the
            // buffer is normalized (second code point becomes ":"). The
            // path must hold only the root, so `file:///w|m` keeps its `|`
            // (the segment is three code points, not a drive letter).
            var seg = raw
            if url.isFile, url.path.count <= 1, url.path.allSatisfy({ $0.isEmpty }),
               isWindowsDriveLetter(raw) {
                seg = String(raw.prefix(1)) + ":" + String(raw.dropFirst(2))
            }
            url.path.append(url.isSpecial ? PercentEncode.encode(seg, using: .path) : seg)
        }

        /// Shorten url's path (URL Standard): remove the last item, if any.
        /// Used by the relative state and by `..` segments. The first item is
        /// the root: for a special URL or one with a host it is the leading
        /// empty segment, and for a hostless path it is the `""` the `/.`
        /// rule depends on — so it is never removed.
        func shortenPath() {
            guard url.path.count > 1 else { return }
            url.path.removeLast()
        }

        // Host parsing (URL Standard) for the file host state. Sets the
        // URL's host from `buffer`; "localhost" and the empty buffer both
        // map to the empty host. The match happens after host parsing, so
        // an IDNA-mapped "localhost" (e.g. from mathematical-bold letters)
        // also maps to the empty host. Returns a validation error, if any.
        func setFileHost(_ buffer: String) -> String? {
            if buffer.isEmpty {
                url.host = .empty
                return nil
            }
            let error = parseHost(buffer, into: &url)
            if error == nil, case let .domain(domain) = url.host,
               domain.lowercased() == "localhost" {
                url.host = .empty
            }
            return error
        }

        parseLoop: while true {
            let ch = c()

            switch state {
            case .schemeStart:
                if let ch, ch.isASCIILetter {
                    buffer = String(ch)
                    state = .scheme
                    advance()
                } else if stateOverride != nil {
                    // With a state override (the protocol setter), a non-alpha
                    // first code point is a failure: the URL is left unchanged.
                    return "invalid-scheme"
                } else {
                    state = .noScheme
                    continue
                }

            case .scheme:
                if let ch, ch.isASCIIAlpha || (ch >= "0" && ch <= "9")
                    || ch == "+" || ch == "-" || ch == "." {
                    buffer.append(ch)
                    advance()
                } else if ch == ":" {
                    let lower = buffer.lowercased()
                    if stateOverride != nil {
                        // The protocol setter: validate the new scheme against
                        // the URL's current scheme and the special/file rules,
                        // then set the scheme and return. The rest of the URL
                        // is preserved.
                        let wasSpecial = url.isSpecial
                        let hadCredentials = !url.username.isEmpty || !url.password.isEmpty
                        let hadPort = url.port != nil
                        let wasFile = url.scheme == "file"
                        let fileHasEmptyHost: Bool = {
                            if case .empty = url.host { return url.hasHost }
                            return false
                        }()
                        if wasSpecial && !isSpecialScheme(lower) { return nil }
                        if !wasSpecial && isSpecialScheme(lower) { return nil }
                        if (hadCredentials || hadPort) && lower == "file" { return nil }
                        if wasFile && fileHasEmptyHost { return nil }
                        url.scheme = lower
                        url.isSpecial = isSpecialScheme(lower)
                        url.isFile = lower == "file"
                        if url.isFile { url.hasHost = true }
                        url.isCannotBeABase = false
                        if let def = Parser.defaultPort(for: lower), url.port == def {
                            url.port = nil
                        }
                        if isInPlace { url0 = url }
                        return nil
                    }
                    // An explicit scheme means the URL is absolute:
                    // reset from any inherited base components.
                    url = ParsedURL()
                    url.scheme = lower
                    url.isCannotBeABase = false
                    if isSpecialScheme(lower) {
                        url.isSpecial = true
                        if lower == "file" {
                            url.isFile = true
                            // File state: "Set url's host to the empty string."
                            // The host is present (empty), not missing.
                            url.hasHost = true
                            state = .file
                            buffer = ""
                            advance()
                        } else {
                            // Special scheme (not file). Per the URL Standard:
                            // if the base is non-null and its scheme matches,
                            // go to special relative or authority state (this
                            // is how `http:foo` against an `http` base becomes
                            // relative); otherwise go to special authority
                            // slashes state (absolute `https://...`).
                            if let b = baseParsed, b.scheme == lower {
                                state = .specialRelativeOrAuthority
                            } else {
                                state = .specialAuthoritySlashes
                            }
                            buffer = ""
                            advance()
                        }
                    } else {
                        url.isSpecial = false
                        // Non-special scheme (URL Standard). If the remaining
                        // input starts with "/", go to path or authority state
                        // and increase pointer by 1 (the path is a list, not
                        // opaque). Otherwise the path is opaque (cannot-be-a-
                        // base): empty path + opaque path state.
                        if pointer + 1 < chars.count && chars[pointer + 1] == "/" {
                            pointer += 1
                            state = .pathOrAuthority
                        } else {
                            url.isCannotBeABase = true
                            url.isOpaquePath = true
                            url.path = []
                            state = .opaquePath
                        }
                        buffer = ""
                        advance()
                    }
                } else {
                    // Not a scheme char and not ":".
                    // Per spec: set buffer to empty, state to no scheme,
                    // and start over from the first code point in input.
                    buffer = ""
                    state = .noScheme
                    pointer = 0
                }

            case .noScheme:
                // No-scheme state (URL Standard).
                if baseParsed == nil || (baseParsed?.isCannotBeABase == true && ch != "#") {
                    // missing-scheme-non-relative-URL: return failure.
                    return "missing-scheme"
                }
                if let b = baseParsed, b.isCannotBeABase {
                    // base has an opaque path and c is "#".
                    url.scheme = b.scheme
                    url.path = b.path
                    url.isOpaquePath = b.isOpaquePath
                    url.query = b.query
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let b = baseParsed, b.scheme == "file" {
                    // Base is a file URL: paths/hosts are NOT inherited for
                    // the file scheme — start a fresh file URL, re-read c.
                    url = ParsedURL()
                    url.scheme = "file"
                    url.isSpecial = true
                    url.isFile = true
                    url.hasHost = true
                    state = .file
                    // decrease pointer by 1 (re-read c): do not advance.
                } else {
                    // base's scheme is not "file": go to relative state, re-read c.
                    state = .relative
                    // decrease pointer by 1 (re-read c): do not advance.
                }

            case .specialRelativeOrAuthority:
                // Special relative or authority state (URL Standard). For a
                // special scheme the parser is lenient about slashes: "//" (or
                // a single "/" or "\", which the ignore-slashes states collapse)
                // starts the authority. File URLs branch to the file states.
                if url.isFile {
                    if ch == "/" || ch == "\\" {
                        state = .fileSlash
                        advance()
                    } else {
                        state = .file
                    }
                } else if ch == "/" && pointer + 1 < chars.count && chars[pointer + 1] == "/" {
                    // "//" seen: consume both, collapse extra slashes, then
                    // authority.
                    pointer += 1
                    url.hasHost = true
                    state = .specialAuthorityIgnoreSlashes
                    advance()
                } else if ch == "/" || ch == "\\" {
                    // A single "/" or "\" (not "//"): special-scheme-missing-
                    // following-solidus validation error. Go to relative state
                    // and re-read c (the scheme state already advanced past
                    // the ":", so c is this slash). This is how `http:/path`
                    // and `http:/` resolve as path-relative URLs.
                    state = .relative
                } else {
                    // No leading "//": special-scheme-missing-following-solidus
                    // validation error. Go to relative state. The scheme
                    // state already advanced past the ":", so c is the code
                    // point after it; do not decrement (this codebase has no
                    // loop auto-increment, unlike the spec's model where
                    // "decrease pointer by 1" would re-read the ":" the loop
                    // had already moved past).
                    state = .relative
                }

            case .specialAuthoritySlashes:
                // Special authority slashes state (URL Standard). If c is "/"
                // and the remaining input starts with "/", go to special
                // authority ignore slashes state and increase pointer by 1.
                // Otherwise, special-scheme-missing-following-solidus
                // validation error: go to special authority ignore slashes
                // state and decrease pointer by 1 (re-read c).
                if ch == "/" && pointer + 1 < chars.count && chars[pointer + 1] == "/" {
                    pointer += 1
                    state = .specialAuthorityIgnoreSlashes
                    advance()
                } else {
                    state = .specialAuthorityIgnoreSlashes
                }

            case .specialAuthorityIgnoreSlashes:
                // Special authority ignore slashes state (URL Standard). If c
                // is neither "/" nor "\", go to authority state and decrease
                // pointer by 1 (re-read c). Otherwise, special-scheme-missing-
                // following-solidus validation error: stay and consume the
                // slash.
                if ch == nil {
                    // EOF: go to authority state (which will parse the empty
                    // host buffer and fail for special schemes).
                    state = .authority
                    url.hasHost = true
                    continue
                }
                if let ch, ch != "/" && ch != "\\" {
                    state = .authority
                    url.hasHost = true
                } else {
                    // Consume the slash/backslash; stay in this state.
                    advance()
                }

            case .authority:
                if ch == "#" {
                    // A special URL with an empty host buffer is a
                    // host-missing failure (http://#).
                    if buffer.isEmpty && url.isSpecial {
                        return "empty-host"
                    }
                    if !buffer.isEmpty {
                        if let err = parseHost(buffer, into: &url) {
                            return err
                        }
                        buffer = ""
                    }
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let ch, ch == "@" {
                    // The spec's authority state on "@": an earlier "@" is
                    // percent-encoded ("%40") into the credentials, and the
                    // buffer is split on the first ":" into username/password
                    // (per-code-point userinfo percent-encoding). The state
                    // stays in authority, so the LAST "@" is the separator.
                    // passwordTokenSeen persists across "@" signs.
                    if atSignSeen {
                        buffer = "%40" + buffer
                    }
                    atSignSeen = true
                    for cp in buffer {
                        if cp == ":" && !passwordTokenSeen {
                            passwordTokenSeen = true
                            continue
                        }
                        let encoded = PercentEncode.encode(String(cp), using: .userInfo)
                        if passwordTokenSeen {
                            url.password += encoded
                        } else {
                            url.username += encoded
                        }
                    }
                    buffer = ""
                    advance()
                } else if let ch, ch == "/" || (url.isSpecial && ch == "\\") || ch == "?" || ch == "#" {
                    // The host state's EOF/terminator handling: a special
                    // URL with an empty host buffer is a host-missing
                    // failure (this covers http://? and http://#). A URL
                    // with credentials but an empty host also fails
                    // (sc://te@s:t@/). A backslash only terminates the
                    // authority for special URLs; for non-special URLs it is
                    // an ordinary host character (and a forbidden host code
                    // point, so the opaque-host parser rejects it).
                    if buffer.isEmpty && (url.isSpecial || atSignSeen) {
                        return "empty-host"
                    }
                    if !buffer.isEmpty {
                        // Split on the last ":" outside brackets to separate
                        // host from port (an IPv6 host keeps its ":" inside
                        // brackets).
                        if let colonIdx = lastColonOutsideBrackets(buffer) {
                            let hostPart = String(buffer[..<colonIdx])
                            let portPart = String(buffer[buffer.index(after: colonIdx)...])
                            // The host state's ":" branch fails for an empty
                            // buffer: an empty host with a port is a
                            // host-missing failure.
                            if hostPart.isEmpty {
                                return "empty-host"
                            }
                            if let err = parseHost(hostPart, into: &url) {
                                return err
                            }
                            if !portPart.isEmpty {
                                if let p = Int(portPart) {
                                    if p < 0 || p > 65535 {
                                        return "port-out-of-range"
                                    }
                                    url.port = p
                                } else {
                                    return "invalid-port"
                                }
                            }
                        } else {
                            if let err = parseHost(buffer, into: &url) {
                                return err
                            }
                        }
                        buffer = ""
                    }
                    if ch == "/" || ch == "\\" {
                        state = .path
                        url.path.append("")
                    } else if ch == "?" {
                        url.query = ""
                        state = .query
                    } else {
                        url.fragment = ""
                        state = .fragment
                    }
                    advance()
                } else if let ch {
                    if buffer.isEmpty { bufferStart = pointer }
                    if ch == "[" { insideBrackets = true }
                    if ch == "]" { insideBrackets = false }
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF: parse the host. Split on the last ":" outside
                    // brackets to separate host from port (the spec's
                    // authority state re-processes the buffer through the
                    // host state, which does this split). A special URL
                    // with an empty host buffer is a host-missing failure.
                    if buffer.isEmpty {
                        if url.isSpecial {
                            return "empty-host"
                        }
                        break parseLoop
                    }
                    if let colonIdx = lastColonOutsideBrackets(buffer) {
                        let hostPart = String(buffer[..<colonIdx])
                        let portPart = String(buffer[buffer.index(after: colonIdx)...])
                        // The host state's ":" branch fails for an empty
                        // buffer: an empty host with a port is a
                        // host-missing failure.
                        if hostPart.isEmpty {
                            return "empty-host"
                        }
                        if let err = parseHost(hostPart, into: &url) {
                            return err
                        }
                        if !portPart.isEmpty {
                            if let p = Int(portPart) {
                                if p > 65535 {
                                    return "port-out-of-range"
                                }
                                url.port = p
                            } else {
                                return "invalid-port"
                            }
                        }
                    } else {
                        if let err = parseHost(buffer, into: &url) {
                            return err
                        }
                    }
                    buffer = ""
                    break parseLoop
                }

            case .host:
                if stateOverride != nil && url.isFile {
                    // The host setter on a file URL defers to the file host
                    // state (the spec's "decrease pointer by 1 and set state
                    // to file host state").
                    state = .fileHost
                    continue
                }
                if ch == ":" && !insideBrackets {
                    // Per the spec: an empty buffer here is a host-missing
                    // failure; the hostname override also forbids a port.
                    if buffer.isEmpty {
                        return "empty-host"
                    }
                    if stateOverride == .hostname {
                        // The hostname setter forbids a port: ":" is a failure.
                        return "invalid-host"
                    }
                    if buffer.hasPrefix("[") {
                        // IPv6.
                        let inner = String(buffer.dropFirst().dropLast())
                        guard let addr = IPv6.parse(inner) else {
                            return "invalid-ipv6"
                        }
                        url.host = .ipv6(addr.pieces)
                        buffer = ""
                        state = .hostPort
                        advance()
                    } else {
                        // Not IPv6: parse the host, then this is a port.
                        if let err = parseHost(buffer, into: &url) {
                            return err
                        }
                        buffer = ""
                        state = .hostPort
                        advance()
                    }
                } else if ch == "@" {
                    if bufferHasForbiddenHost {
                        return "forbidden-host-code-point"
                    }
                    let parts = splitBufferOnFirstColon(buffer)
                    url.username = PercentEncode.encode(parts.0, using: .userInfo)
                    url.password = PercentEncode.encode(parts.1, using: .userInfo)
                    buffer = ""
                    if stateOverride != nil {
                        // The host setter with "@": the credentials are set,
                        // then the hostname state parses the (empty) host.
                        // With no further input the hostname state's EOF
                        // branch returns failure for an empty host with
                        // credentials, leaving the URL unchanged. Return the
                        // failure directly: re-entering the hostname state
                        // would re-process "@" and spin.
                        return "empty-host"
                    }
                    state = .hostname
                    advance()
                } else if let ch, ch == "/" || ch == "?" || ch == "#"
                    || (url.isSpecial && ch == "\\") {
                    // Terminator: parse the host and stop (the setter form
                    // does not continue into the path/query/fragment). Per
                    // the spec, a backslash is only a terminator for special
                    // URLs; for a non-special URL it is an ordinary host
                    // character (WPT host#37 "example.com\stuff").
                    if stateOverride != nil {
                        if buffer.isEmpty {
                            // Per the spec: a special URL with an empty buffer
                            // is a host-missing failure (the URL is left
                            // unchanged); a non-special URL clears its host.
                            if url.isSpecial {
                                return "empty-host"
                            }
                            if !url.username.isEmpty || !url.password.isEmpty || url.port != nil {
                                return "empty-host"
                            }
                            url.host = .empty
                            url.hasHost = true
                        } else {
                            if let err = parseHost(buffer, into: &url) {
                                return err
                            }
                            url.hasHost = true
                        }
                        buffer = ""
                        if isInPlace { url0 = url }
                        return nil
                    }
                    if let err = parseHost(buffer, into: &url) {
                        return err
                    }
                    url.hasHost = true
                    buffer = ""
                    if ch == "/" || ch == "\\" {
                        state = .path
                        url.path.append("")
                    } else if ch == "?" {
                        url.query = ""
                        state = .query
                    } else {
                        url.fragment = ""
                        state = .fragment
                    }
                    advance()
                } else if let ch {
                    if ch == "[" { insideBrackets = true }
                    // The spec's host state appends c without a forbidden
                    // check; the forbidden-host rejection happens in host
                    // parsing, which only rejects code points outside an
                    // IPv6 literal. Track forbidden code points here so the
                    // "@" branch can reject them, but only outside brackets.
                    // The "]" is checked before it clears insideBrackets so
                    // the closing bracket of an IPv6 literal is not marked
                    // forbidden (WPT host#43 "[::1]").
                    if ch != "]", !insideBrackets, isForbiddenHostCodePoint(ch) {
                        bufferHasForbiddenHost = true
                    }
                    if ch == "]" { insideBrackets = false }
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF.
                    if stateOverride != nil {
                        // A forbidden host code point outside brackets is a
                        // failure (host parsing rejects them); inside an IPv6
                        // literal the brackets are the delimiters and the
                        // code points between them are the address (WPT
                        // host#43 "[::1]").
                        if bufferHasForbiddenHost, !insideBrackets {
                            return "forbidden-host-code-point"
                        }
                        if buffer.isEmpty {
                            // Same rules as the terminator branch.
                            if url.isSpecial {
                                return "empty-host"
                            }
                            if !url.username.isEmpty || !url.password.isEmpty || url.port != nil {
                                return "empty-host"
                            }
                            url.host = .empty
                            url.hasHost = true
                        } else {
                            if let err = parseHost(buffer, into: &url) {
                                return err
                            }
                            url.hasHost = true
                        }
                        buffer = ""
                        if isInPlace { url0 = url }
                        return nil
                    }
                    if let err = parseHost(buffer, into: &url) {
                        return err
                    }
                    url.hasHost = true
                    buffer = ""
                    break parseLoop
                }

            case .hostname:
                if stateOverride != nil && url.isFile {
                    // The hostname/host setter on a file URL defers to the
                    // file host state (the spec's "decrease pointer by 1 and
                    // set state to file host state").
                    state = .fileHost
                    continue
                }
                if ch == ":" && !insideBrackets {
                    // Per the spec: an empty buffer here is a host-missing
                    // failure; the hostname override also forbids a port.
                    if buffer.isEmpty {
                        return "empty-host"
                    }
                    if stateOverride == .hostname {
                        // The hostname setter forbids a port: ":" is a failure.
                        return "invalid-host"
                    }
                    if buffer.hasPrefix("[") {
                        // IPv6.
                        let inner = String(buffer.dropFirst().dropLast())
                        guard let addr = IPv6.parse(inner) else {
                            return "invalid-ipv6"
                        }
                        url.host = .ipv6(addr.pieces)
                        buffer = ""
                        state = .hostPort
                        advance()
                    } else {
                        if let err = parseHost(buffer, into: &url) {
                            return err
                        }
                        buffer = ""
                        state = .hostPort
                        advance()
                    }
                } else if ch == "@" {
                    if bufferHasForbiddenHost {
                        return "forbidden-host-code-point"
                    }
                    let parts = splitBufferOnFirstColon(buffer)
                    url.username = PercentEncode.encode(parts.0, using: .userInfo)
                    url.password = PercentEncode.encode(parts.1, using: .userInfo)
                    buffer = ""
                    if stateOverride != nil {
                        // The host/hostname setter with "@": the credentials
                        // are set, then the hostname state parses the (empty)
                        // host. With no further input the hostname state's
                        // EOF branch returns failure for an empty host with
                        // credentials, leaving the URL unchanged. Return the
                        // failure directly: re-entering the hostname state
                        // would re-process "@" and spin.
                        return "empty-host"
                    }
                    state = .hostname
                    advance()
                } else if let ch, ch == "/" || ch == "?" || ch == "#"
                    || (url.isSpecial && ch == "\\") {
                    // Terminator: parse the host and stop (the setter form
                    // does not continue into the path/query/fragment). Per
                    // the spec, a backslash is only a terminator for special
                    // URLs; for a non-special URL it is an ordinary host
                    // character (WPT host#37 "example.com\stuff"). Per
                    // the spec: empty buffer with credentials or a port is
                    // failure; empty buffer otherwise sets an empty host.
                    if stateOverride != nil {
                        if buffer.isEmpty {
                            // Per the spec: a special URL with an empty buffer
                            // is a host-missing failure (the URL is left
                            // unchanged); an empty buffer with credentials or
                            // a port is also failure; otherwise an empty
                            // buffer sets an empty host.
                            if url.isSpecial {
                                return "empty-host"
                            }
                            if !url.username.isEmpty || !url.password.isEmpty || url.port != nil {
                                return "empty-host"
                            }
                            url.host = .empty
                            url.hasHost = true
                        } else {
                            if let err = parseHost(buffer, into: &url) {
                                return err
                            }
                            url.hasHost = true
                        }
                        buffer = ""
                        if isInPlace { url0 = url }
                        return nil
                    }
                    if let err = parseHost(buffer, into: &url) {
                        return err
                    }
                    url.hasHost = true
                    buffer = ""
                    if ch == "/" || ch == "\\" {
                        state = .path
                        url.path.append("")
                    } else if ch == "?" {
                        url.query = ""
                        state = .query
                    } else {
                        url.fragment = ""
                        state = .fragment
                    }
                    advance()
                } else if let ch {
                    if ch == "[" { insideBrackets = true }
                    if ch == "]" { insideBrackets = false }
                    if isForbiddenHostCodePoint(ch) {
                        bufferHasForbiddenHost = true
                    }
                    buffer.append(ch)
                    advance()
                } else {
                    // EOF.
                    if stateOverride != nil {
                        // Per the spec: a special URL with an empty buffer is
                        // a host-missing failure (the URL is left unchanged);
                        // an empty buffer with credentials or a port is also
                        // failure; otherwise an empty buffer sets an empty
                        // host and a non-empty buffer is parsed.
                        if buffer.isEmpty {
                            if url.isSpecial {
                                return "empty-host"
                            }
                            if !url.username.isEmpty || !url.password.isEmpty || url.port != nil {
                                return "empty-host"
                            }
                            url.host = .empty
                            url.hasHost = true
                        } else {
                            if let err = parseHost(buffer, into: &url) {
                                return err
                            }
                            url.hasHost = true
                        }
                        buffer = ""
                        if isInPlace { url0 = url }
                        return nil
                    }
                    if let err = parseHost(buffer, into: &url) {
                        return err
                    }
                    url.hasHost = true
                    buffer = ""
                    if stateOverride != nil {
                        if isInPlace { url0 = url }
                        return nil
                    }
                    break parseLoop
                }

            case .hostPortStart:
                if let ch, ch.isASCIIDigit
                    || (url.isSpecial && ch == "*") {
                    state = .hostPort
                    if ch == "*" { continue }
                    buffer = String(ch)
                    advance()
                } else {
                    state = .path
                }

            case .hostPort:
                if let ch, ch.isASCIIDigit {
                    buffer.append(ch)
                    advance()
                } else if ch == "@" || ch == "/" || ch == "\\"
                    || ch == "?" || ch == "#" || ch == nil
                    || stateOverride != nil {
                    // The spec's terminator branch: EOF, /, ?, #, a special
                    // URL's \, or any code point when a state override is
                    // given (the port setter's value ends at its first
                    // non-digit; the host setter's value reaches the port
                    // state and ends the same way).
                    if !buffer.isEmpty {
                        let p = Int(buffer)!
                        if p > 65535 {
                            // Port out of range. The host setter's value has
                            // already set the host, so the URL keeps the host
                            // with its existing port (WPT host#45). The port
                            // setter with an out-of-range value fails and
                            // leaves the URL unchanged.
                            if stateOverride == .host {
                                if isInPlace { url0 = url }
                                return nil
                            }
                            return "port-out-of-range"
                        }
                        // A port equal to the scheme's default port is null
                        // (the spec's "Set url's port to null if port is
                        // url's scheme's default port").
                        if let def = Parser.defaultPort(for: url.scheme), p == def {
                            url.port = nil
                        } else {
                            url.port = p
                        }
                        buffer = ""
                        if stateOverride != nil {
                            // The port setter: done, the rest of the value is
                            // not consumed (WPT port#6-12, host#16/41/42/45).
                            if isInPlace { url0 = url }
                            return nil
                        }
                    } else if stateOverride != nil {
                        // Empty buffer with a state override: the host
                        // setter's value has already set the host, so the
                        // URL is kept with its existing port (WPT
                        // host#16/41/42/45). The port setter with an empty
                        // value is handled by the setter itself.
                        if isInPlace { url0 = url }
                        return nil
                    }
                    if ch == "@" {
                        // Re-process as authority.
                        state = .authority
                    } else if ch == nil {
                        // EOF: done.
                        break parseLoop
                    } else {
                        state = .path
                    }
                } else {
                    return "invalid-port"
                }

            case .file:
                // File state (URL Standard). The scheme was just consumed, so
                // c is the code point after "file:".
                if let ch, ch == "/" || ch == "\\" {
                    // "/" or "\" -> file slash state.
                    state = .fileSlash
                    advance()
                } else if let b = baseParsed, b.isFile {
                    // Inherit the base's file-URL parts.
                    url.host = b.host
                    url.path = b.path
                    url.query = b.query
                    if ch == "?" {
                        url.query = ""
                        state = .query
                        advance()
                    } else if ch == "#" {
                        url.fragment = ""
                        state = .fragment
                        advance()
                    } else if let ch {
                        url.query = nil
                        let remaining = String(chars[pointer...])
                        if startsWithWindowsDriveLetter(remaining) {
                            url.path = []
                        } else if !(remaining.hasPrefix(".") && pathHasDriveLetter(url.path)) {
                            // A plain relative segment replaces the base's
                            // last segment. "." / ".." against a drive-letter
                            // path is left to the path state, which shortens
                            // with the file drive-letter guard; shortening here
                            // would remove the drive letter's trailing segment.
                            url.shortenPath()
                        }
                        state = .path
                        // "decrease pointer by 1": this loop does not
                        // auto-increment, so do not advance.
                    } else {
                        state = .path
                        break parseLoop
                    }
                } else {
                    // No base (or a non-file base): go to path state,
                    // re-reading c. The scheme state already advanced past
                    // the ":", so c is the code point after it; do not
                    // advance (this codebase has no loop auto-increment).
                    // Seed the root path: a file URL's path always starts
                    // with the empty root segment (WPT file:.//p -> //p).
                    url.path = [""]
                    state = .path
                }

            case .fileSlash:
                // File slash state (URL Standard). Inherits the base's host
                // (and the drive-letter quirk for base path[0]); the base's
                // path and query are inherited only by file state.
                if let ch, ch == "/" || ch == "\\" {
                    // "/" or "\" -> file host state.
                    state = .fileHost
                    advance()
                } else if ch == nil {
                    // EOF: inherit the base's host. If the base's path holds
                    // a Windows drive letter, the input was just "/" against
                    // a drive-letter path, so keep that path (the drive
                    // letter must survive); otherwise reset to the root.
                    if let b = baseParsed, b.isFile {
                        url.host = b.host
                        if pathHasDriveLetter(b.path) {
                            // Keep the drive letter and the root, drop the
                            // segments after it: the input was just "/" and
                            // the drive letter must survive. A trailing empty
                            // segment keeps the path's trailing slash.
                            var kept: [String] = []
                            for seg in b.path {
                                kept.append(seg)
                                if isNormalizedWindowsDriveLetter(seg) { break }
                            }
                            kept.append("")
                            url.path = kept
                        }
                    }
                    break parseLoop
                } else {
                    if let b = baseParsed, b.isFile {
                        url.host = b.host
                        // An absolute path (the input started with "/") does
                        // not inherit the base's path; reset it so the path
                        // state rebuilds from the root.
                        url.path = []
                        // Drive-letter quirk: if the rest of the input does
                        // not start with a Windows drive letter and the
                        // base's path[0] is a normalized Windows drive
                        // letter, append it to our path.
                        let remaining = String(chars[pointer...])
                        if !startsWithWindowsDriveLetter(remaining),
                           let first = b.path.first,
                           isNormalizedWindowsDriveLetter(first) {
                            url.path.append(first)
                        }
                    }
                    // Other code point -> path state, re-reading c. The
                    // file state already advanced past the leading "/", so
                    // c is the code point after it; do not decrement (this
                    // codebase has no loop auto-increment). Seed the root
                    // path (WPT file:/.//p -> //p).
                    url.path = [""]
                    state = .path
                }

            case .fileHost:
                // File host state (URL Standard). "decrease pointer by 1"
                // means re-read c, which this loop does by not advancing.
                if ch == nil {
                    // EOF. A Windows drive letter in the buffer goes to
                    // path state with the buffer kept; otherwise the host
                    // is the buffer (empty buffer -> empty host) and we end.
                    if !buffer.isEmpty && isWindowsDriveLetter(buffer) {
                        state = .path
                    } else {
                        if let err = setFileHost(buffer) { return err }
                        buffer = ""
                        if stateOverride != nil {
                            if isInPlace { url0 = url }
                            return nil
                        }
                        break parseLoop
                    }
                } else if let ch, ch == "/" || ch == "\\" || ch == "?" || ch == "#" {
                    if !buffer.isEmpty && isWindowsDriveLetter(buffer) {
                        // Drive letter: keep the buffer for path state.
                        state = .path
                    } else {
                        if let err = setFileHost(buffer) { return err }
                        buffer = ""
                        if stateOverride != nil {
                            if isInPlace { url0 = url }
                            return nil
                        }
                        if ch == "/" || ch == "\\" {
                            // "/" or "\" -> path state. Leave the pointer ON
                            // the slash so path state consumes it as the
                            // leading path segment (the empty first segment
                            // for file:///...). Do not decrement: the old
                            // pointer -= 1 re-read the previous character and
                            // double-counted the slash.
                            state = .path
                        } else if ch == "?" {
                            url.query = ""
                            state = .query
                            advance()
                        } else {
                            url.fragment = ""
                            state = .fragment
                            advance()
                        }
                    }
                } else if let ch {
                    if isForbiddenHostCodePoint(ch) { bufferHasForbiddenHost = true }
                    buffer.append(ch)
                    advance()
                }

            case .relativeSlash:
                if url.isSpecial && (c() == "/" || c() == "\\") {
                    url.path = []
                    if pointer + 1 < chars.count && (chars[pointer + 1] == "/" || chars[pointer + 1] == "\\") {
                        // "//" or "\\": scheme-relative authority. Go to the
                        // special authority ignore slashes state (entered at
                        // the current pointer), which collapses any run of
                        // slashes — including a third one, as in "///host" —
                        // before reaching the authority.
                        url.hasHost = true
                        state = .specialAuthorityIgnoreSlashes
                    } else {
                        state = .path
                    }
                } else if c() == "/" {
                    // The spec's second branch: any URL (special or not) whose
                    // relative slash sees "/" goes to the authority state, so
                    // "///host" against a base drops the base's host. When the
                    // next code point is also "/", the run of slashes is the
                    // (empty) authority delimiter: consume both, reset the host,
                    // and let the path state rebuild from the remaining slashes.
                    // A single "/" followed by a non-slash keeps the base's host
                    // (WPT /i vs /// against sc:// bases).
                    url.path = []
                    if pointer + 1 < chars.count && chars[pointer + 1] == "/" {
                        url.host = .empty
                        url.hasHost = true
                        pointer += 1 // consume the second "/"
                        advance()
                        state = .authority
                        buffer = ""
                    } else {
                        state = .authority
                        buffer = ""
                    }
                } else {
                    if let b = baseParsed {
                        url.username = b.username
                        url.password = b.password
                        url.host = b.host
                        url.port = b.port
                    }
                    state = .path
                    // Do not advance; re-read c in path state (per spec, decrease pointer by 1).
                }

            case .pathOrAuthority:
                // Path or authority state (URL Standard). If c is "/", go to
                // authority state (the host is present, possibly empty) and
                // consume the "/". Otherwise go to path state and decrease
                // pointer by 1 (re-read c); the path is a list.
                if ch == "/" {
                    url.hasHost = true
                    state = .authority
                    advance()
                } else {
                    state = .path
                    if pointer > 0 { pointer -= 1 }
                }

            case .opaquePath:
                // Opaque path state (URL Standard). The path is a single URL
                // path segment accumulated in the buffer code point by code
                // point, percent-encoded with the C0 control set. "?" starts
                // the query, "#" the fragment.
                if ch == "?" {
                    url.path.append(PercentEncode.encode(buffer, using: .c0Control))
                    buffer = ""
                    url.query = ""
                    state = .query
                    advance()
                } else if ch == "#" {
                    url.path.append(PercentEncode.encode(buffer, using: .c0Control))
                    buffer = ""
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let ch {
                    if ch == " " {
                        // Invalid-URL-unit validation error. A space before
                        // "?" or "#" is encoded as "%20"; otherwise a literal
                        // space is appended.
                        if pointer + 1 < chars.count
                            && (chars[pointer + 1] == "?" || chars[pointer + 1] == "#") {
                            buffer.append("%20")
                        } else {
                            buffer.append(" ")
                        }
                    } else {
                        buffer.append(ch)
                    }
                    advance()
                } else {
                    // EOF: append the accumulated segment.
                    url.path.append(PercentEncode.encode(buffer, using: .c0Control))
                    buffer = ""
                    break parseLoop
                }

            case .pathStart:
                // Path start state (URL Standard). Reached by the pathname
                // setter (the state override form). For a special URL a
                // backslash is an invalid-reverse-solidus error but still
                // starts the path; any other code point goes to path state,
                // re-read unless it is a slash. For a non-special URL the
                // `?`/`#` branches only apply without a state override, so
                // a leading `?`/`#` is an ordinary path character (WPT
                // pathname#16-21). With a state override and a null host at
                // EOF, the empty root segment is appended.
                //
                // This loop has no auto-advance: each branch that consumes a
                // code point calls advance() itself.
                if url.isSpecial {
                    if let ch, ch == "\\" {
                        // invalid-reverse-solidus: still starts the path.
                        state = .path
                        advance()
                    } else if let ch, ch != "/" {
                        // Go to path state and re-read c (do not advance).
                        state = .path
                    } else if let ch {
                        // A slash: consume it, then path state.
                        state = .path
                        advance()
                    } else {
                        // EOF with a state override and a null host: append
                        // the root segment.
                        if stateOverride != nil, !url.hasHost {
                            url.path.append("")
                        }
                        break parseLoop
                    }
                } else if let ch {
                    // Non-special: go to path state and re-read c.
                    state = .path
                } else {
                    // EOF.
                    if stateOverride != nil, !url.hasHost {
                        url.path.append("")
                    }
                    break parseLoop
                }

            case .path:
                if let ch, ch == "/" || (url.isSpecial && ch == "\\") {
                    // Flush buffer (even if empty) to end the current segment.
                    // A backslash only separates path segments for special
                    // URLs; for non-special URLs it is an ordinary character.
                    flushPathSegment(c: ch)
                    advance()
                } else if let ch, ch == "?" || ch == "#" {
                    // With a state override, `?` and `#` are ordinary path
                    // characters (the spec's terminator branch requires
                    // "state override is not given"). Without one they end the
                    // path and start the query or fragment.
                    if stateOverride == nil {
                        flushPathSegment(c: ch)
                        if ch == "?" {
                            url.query = ""
                            state = .query
                        } else {
                            url.fragment = ""
                            state = .fragment
                        }
                        advance()
                    } else {
                        buffer.append(PercentEncode.encode(String(ch), using: .path))
                        advance()
                    }
                } else if let ch {
                    // The spec percent-encodes each code point with the path
                    // percent-encode set as it is accumulated, so the buffer
                    // holds the encoded segment text.
                    buffer.append(PercentEncode.encode(String(ch), using: .path))
                    advance()
                } else {
                    // EOF: flush buffer.
                    flushPathSegment(c: nil)
                    break parseLoop
                }

            case .relative:
                // Relative state (URL Standard).
                // Assert: base's scheme is not "file".
                // Set url's scheme to base's scheme. The scheme state may
                // have reset url (an explicit scheme means absolute), so
                // re-copy the base's components here; this is a no-op when
                // they were already inherited from the upfront base copy.
                if let b = baseParsed {
                    url.scheme = b.scheme
                    url.isSpecial = b.isSpecial
                    url.isFile = b.isFile
                    url.username = b.username
                    url.password = b.password
                    url.host = b.host
                    url.hasHost = b.hasHost
                    url.port = b.port
                    url.path = b.path
                    url.isOpaquePath = b.isOpaquePath
                    url.query = b.query
                }
                if let ch, ch == "/" || (url.isSpecial && ch == "\\") {
                    // Set state to relative slash state.
                    state = .relativeSlash
                } else if let ch, ch == "?" {
                    // Set url's query to the empty string, and state to query state.
                    url.query = ""
                    state = .query
                    advance()
                } else if let ch, ch == "#" {
                    // Set url's fragment to the empty string and state to fragment state.
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if let ch {
                    // c is not EOF:
                    // Set url's query to null.
                    url.query = nil
                    // A base with a host and an empty path still has a root:
                    // seed the empty string so a relative segment lands after
                    // it (sc://ñ + x -> /x, not x). The seed replaces the
                    // shorten step (shortening an empty path is a no-op).
                    if url.path.isEmpty && url.hasHost {
                        url.path.append("")
                    } else if !url.path.isEmpty {
                        // Shorten url's path (remove last item).
                        url.path.removeLast()
                    }
                    // Set state to path state and decrease pointer by 1.
                    // In this implementation, "decrease pointer by 1" means
                    // do not advance (the loop has no auto-increment).
                    state = .path
                } else {
                    // c is EOF: do nothing.
                    break parseLoop
                }

            case .query:
                if ch == "#" && stateOverride == nil {
                    // Flush query buffer.
                    let set: PercentEncodeSet = url.isSpecial ? .specialQuery : .query
                    url.query = PercentEncode.encode(buffer, using: set)
                    buffer = ""
                    url.fragment = ""
                    state = .fragment
                    advance()
                } else if ch == nil {
                    // EOF: flush.
                    let set: PercentEncodeSet = url.isSpecial ? .specialQuery : .query
                    url.query = PercentEncode.encode(buffer, using: set)
                    buffer = ""
                    break parseLoop
                } else if let ch {
                    buffer.append(ch)
                    advance()
                }

            case .fragment:
                if ch == nil {
                    // EOF: flush.
                    url.fragment = PercentEncode.encode(buffer, using: .fragment)
                    buffer = ""
                    break parseLoop
                } else if let ch {
                    buffer.append(ch)
                    advance()
                }
            }
        }

        // After the loop, flush any remaining buffer.
        if !buffer.isEmpty {
            switch state {
            case .query:
                let set: PercentEncodeSet = url.isSpecial ? .specialQuery : .query
                url.query = PercentEncode.encode(buffer, using: set)
            case .fragment:
                url.fragment = PercentEncode.encode(buffer, using: .fragment)
            case .path, .relative:
                url.path.append(buffer)
            default:
                break
            }
        }

        // If the URL is special and has no path, add an empty path.
        if url.isSpecial && url.path.isEmpty {
            url.path = [""]
        }

        // Write the result back. The plain (return) form always writes the
        // result; the in-place setter form writes it only on success (a
        // failure leaves the caller's URL unchanged).
        if allowFailure || isInPlace {
            url0 = url
        }
        return nil
    }

    // MARK: - Host parsing

    /// Parse the host buffer into the URL's host.
    private static func parseHost(_ buffer: String, into url: inout ParsedURL) -> String? {
        if buffer.isEmpty {
            if url.isSpecial {
                return "empty-host"
            }
            return nil
        }

        // IPv6.
        if buffer.hasPrefix("[") && buffer.hasSuffix("]") {
            let inner = String(buffer.dropFirst().dropLast())
            guard let addr = IPv6.parse(inner) else {
                return "invalid-ipv6"
            }
            url.host = .ipv6(addr.pieces)
            return nil
        }

        if url.isSpecial {
            // The spec percent-decodes the host before domain/IPv4 parsing
            // (a percent-encoded byte is a validation error, not a failure),
            // then lowercases for special URLs.
            let host = PercentEncode.decode(buffer).lowercased()
            // The domain parser (beStrict=false): ASCII domains pass through
            // (lowercased, with the forbidden-domain-code-point and empty
            // checks); non-ASCII domains run UTS #46 ToASCII.
            guard let asciiDomain = DomainToASCII.toASCII(host, isBasicURL: true) else {
                return "invalid-host"
            }
            // If the domain ends in a number, try IPv4 parsing; else the
            // domain is the host.
            if endsInANumber(asciiDomain) {
                guard let ipv4 = IPv4.parse(asciiDomain) else {
                    return "invalid-host"
                }
                url.host = .ipv4(ipv4)
                return nil
            }
            url.host = .domain(asciiDomain)
            return nil
        } else {
            // Non-special: the opaque-host parser. It checks forbidden host
            // code points, then percent-encodes with the C0 control set (which
            // includes all code points above U+007E, so non-ASCII hosts are
            // percent-encoded).
            if HostCodePoint.containsForbiddenHost(buffer) {
                return "invalid-host"
            }
            // A "%" not followed by two ASCII hex digits, and a code point
            // that is not a URL code point, are validation errors, not
            // failures: the spec records them and continues, so the code
            // points are percent-encoded below rather than rejected.
            let chars = Array(buffer)
            var i = 0
            while i < chars.count {
                let ch = chars[i]
                if ch == "%" {
                    // A "%" needs two ASCII hex digits after it; a "%" at the
                    // very end of the host, or one not followed by two hex
                    // digits, is left as-is.
                    if i + 2 >= chars.count ||
                        !isASCIIHexDigit(chars[i + 1]) || !isASCIIHexDigit(chars[i + 2]) {
                        i += 1
                        continue
                    }
                    i += 3
                    continue
                }
                i += 1
            }
            let encoded = PercentEncode.encode(buffer, using: .c0Control)
            url.host = .domain(encoded)
            return nil
        }
    }

    /// True when `c` is a URL code point: U+0020 to U+007E, or anything
    /// above U+007E that is not a surrogate or noncharacter. (The spec's
    /// "URL code point" is a scalar value; for M2 we accept all scalars
    /// above U+007E.)
    private static func isURLCodePoint(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return true }
        // ASCII: U+0000 to U+001F and U+007F are not URL code points; the
        // rest (U+0020 to U+007E) are.
        return a >= 0x20 && a <= 0x7E
    }

    /// True when `c` is an ASCII hex digit (0-9, a-f, A-F).
    private static func isASCIIHexDigit(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return (a >= 0x30 && a <= 0x39) || (a >= 0x61 && a <= 0x66) || (a >= 0x41 && a <= 0x46)
    }

    /// The "ends in a number" checker, per the URL Standard: split on ".",
    /// drop a trailing empty item, and return true when the last item is
    /// non-empty and either contains only ASCII digits or is "0x"/"0X"
    /// followed by zero or more ASCII hex digits.
    private static func endsInANumber(_ input: String) -> Bool {
        guard !input.isEmpty else { return false }
        var parts = strictlySplit(input, on: ".")
        if parts.last == "" && parts.count > 1 {
            parts.removeLast()
        }
        guard let last = parts.last, !last.isEmpty else { return false }
        // Only-ASCII-digits branch.
        if last.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }) {
            return true
        }
        // "0x"/"0X" followed by zero or more ASCII hex digits.
        let scalars = Array(last.unicodeScalars)
        guard scalars.count >= 2, scalars[0].value == 0x30,
              scalars[1].value == 0x78 || scalars[1].value == 0x58 else {
            return false
        }
        return scalars.dropFirst(2).allSatisfy { cp in
            (cp.value >= 0x30 && cp.value <= 0x39) ||
            (cp.value >= 0x61 && cp.value <= 0x66) ||
            (cp.value >= 0x41 && cp.value <= 0x46)
        }
    }

    /// Infra's "strictly split": split on the separator, keeping empty parts.
    private static func strictlySplit(_ s: String, on sep: Character) -> [String] {
        var out: [String] = []
        var current = ""
        for ch in s {
            if ch == sep {
                out.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        out.append(current)
        return out
    }

    // MARK: - Helpers

    /// True when `scheme` is a special scheme.
    static func isSpecialScheme(_ scheme: String) -> Bool {
        switch scheme {
        case "http", "https", "ftp", "file", "ws", "wss":
            return true
        default:
            return false
        }
    }

    /// The default port for a special scheme, or `nil`.
    static func defaultPort(for scheme: String) -> Int? {
        switch scheme {
        case "http", "ws": return 80
        case "https", "wss": return 443
        case "ftp": return 21
        default: return nil
        }
    }

    /// True when `c` is a C0 control (U+0000–U+001F) or a space (U+0020).
    private static func isC0ControlOrSpace(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return a <= 0x20
    }

    /// True when `c` is a forbidden host code point.
    private static func isForbiddenHostCodePoint(_ c: Character) -> Bool {
        HostCodePoint.forbiddenHost.contains(c)
    }

    /// True when `c` must be percent-encoded by the C0 control set.
    private static func isC0ControlPercentEncode(_ c: Character?) -> Bool {
        guard let c else { return false }
        guard let a = c.asciiValue else { return true }
        return a <= 0x1F || a >= 0x7F
    }

    /// Split `buffer` on the first `:` into `(username, password)`.
    private static func splitBufferOnFirstColon(_ buffer: String) -> (String, String) {
        if let idx = buffer.firstIndex(of: ":") {
            return (String(buffer[..<idx]), String(buffer[buffer.index(after: idx)...]))
        }
        return (buffer, "")
    }
}

// MARK: - Character helpers

private extension Character {
    var isASCIILetter: Bool {
        guard let a = asciiValue else { return false }
        return (a >= 0x41 && a <= 0x5A) || (a >= 0x61 && a <= 0x7A)
    }
    var isASCIIAlpha: Bool { isASCIILetter }
    var isASCIIDigit: Bool {
        guard let a = asciiValue else { return false }
        return a >= 0x30 && a <= 0x39
    }
}
