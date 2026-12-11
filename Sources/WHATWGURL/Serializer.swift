// The URL serializer, per the URL Standard.
//
// M2: the full serializer. Produces the `href` and the component accessors
// (host, port, pathname) from the structured `ParsedURL` form the parser
// builds. Special-URL rules, default-port suppression, and opaque-path
// handling are all implemented here.

import Foundation

enum Serializer {
    // MARK: href

    /// Serialize `url` to its `href` form.
    static func serialize(_ url: ParsedURL) -> String {
        var s = url.scheme + ":"
        // A host is either missing or a string; the empty string is a real
        // host (`foo://` keeps its `//`). `hasHost` is set by the parser when
        // `//` is seen (authority/host states) or the file state sets the
        // host to the empty string. Special URLs always have a host.
        let hasAuthority = url.isSpecial || url.hasHost
            || !url.username.isEmpty || !url.password.isEmpty
        if hasAuthority {
            s += "//"
            if !url.username.isEmpty || !url.password.isEmpty {
                s += url.username
                if !url.password.isEmpty { s += ":" + url.password }
                s += "@"
            }
            s += host(url)
            let p = port(url)
            if !p.isEmpty { s += ":" + p }
        }
        s += hrefPath(url)
        if let q = url.query { s += "?" + q }
        if let f = url.fragment { s += "#" + f }
        return s
    }

    // MARK: origin

    /// The origin, per the URL Standard's origin rules. A `blob:` URL's
    /// origin is the origin of the URL in its path, when that URL is `http`
    /// or `https` (otherwise `null`).
    static func origin(_ url: ParsedURL) -> String {
        if url.scheme == "blob" {
            // The blob URL's path is the inner URL. Parse it and return its
            // origin; if it is not a special (http/https) URL, the origin is
            // null.
            let inner = url.path.joined(separator: "/")
            let (innerURL, err) = Parser.parse(inner, base: nil)
            guard err == nil, let innerURL else { return "null" }
            let iu = innerURL.url
            if iu.isSpecial && (iu.scheme == "http" || iu.scheme == "https") {
                return origin(iu)
            }
            return "null"
        }
        guard url.isSpecial else { return "null" }
        var s = url.scheme + "://" + host(url)
        let p = port(url)
        if !p.isEmpty { s += ":" + p }
        return s
    }

    // MARK: component accessors

    /// The host only (the WHATWG `hostname` accessor; IPv6 in brackets).
    static func host(_ url: ParsedURL) -> String {
        switch url.host {
        case .empty:
            return ""
        case .ipv4(let v):
            return IPv4.serialize(v)
        case .ipv6(let pieces):
            return "[" + IPv6.serialize(IPv6.Address(pieces)) + "]"
        case .domain(let d):
            return d
        }
    }

    /// The port as a string; empty when the port is the scheme's default
    /// (special URLs only). Non-special URLs always keep their port.
    static func port(_ url: ParsedURL) -> String {
        guard let p = url.port else { return "" }
        if url.isSpecial, let def = Parser.defaultPort(for: url.scheme), p == def {
            return ""
        }
        return String(p)
    }

    /// The path (the WHATWG `pathname` accessor). Special URLs always have a
    /// leading `/`. When the first segment is `""` (the root produced by a
    /// leading `/`), it is dropped and the slash is prepended; otherwise
    /// (e.g. a file URL whose first segment is a normalized Windows drive
    /// letter) the whole path is joined and a `/` is prepended. An opaque
    /// path (a URL path segment) serializes as the segment itself, with no
    /// leading `/` and no joining.
    static func path(_ url: ParsedURL) -> String {
        if url.isOpaquePath {
            return url.path.joined(separator: "")
        }
        if url.isSpecial {
            guard let first = url.path.first else { return "/" }
            if first.isEmpty {
                let rest = url.path.dropFirst().joined(separator: "/")
                return "/" + rest
            }
            return "/" + url.path.joined(separator: "/")
        }
        return url.path.joined(separator: "/")
    }

    /// The path as it appears in the `href` serialization. For non-special
    /// URLs with no host whose path has at least three segments and whose
    /// first two are both empty, the serializer emits a leading `/.` before
    /// the joined path (the URL Standard's "host is null and the first path
    /// item is the empty string" rule). The `pathname` accessor does NOT
    /// include this prefix — it is only in the href.
    static func hrefPath(_ url: ParsedURL) -> String {
        if url.isOpaquePath {
            return url.path.joined(separator: "")
        }
        if url.isSpecial {
            return path(url)
        }
        if !url.hasHost, url.path.count > 2, url.path.first == "", url.path[1] == "" {
            return "/." + url.path.joined(separator: "/")
        }
        return url.path.joined(separator: "/")
    }
}
