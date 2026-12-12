# swift-url

URLs for Swift exactly as browsers read them: a parser, serializer and editor that follows the WHATWG URL Standard, with internationalized domain names (UTS #46), `application/x-www-form-urlencoded` query parameters, and the web-platform-tests suite as its oracle. No dependencies. Works on macOS, iOS and Linux.

Status: v0.1.1. See `ROADMAP.md`, `STATUS.md`, and `CHANGELOG.md`. License: MIT.

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/BITS-Freeware/swift-url.git", from: "0.1.1")
],
targets: [
    .target(name: "MyTarget", dependencies: [.product(name: "WHATWGURL", package: "swift-url")])
]
```

## API guide

Every example below is verified against the real API by `READMEExampleTests`.

### Parsing and serializing

```swift
import WHATWGURL

let url = WebAddress("https://example.com/path?q=1#frag")!
url.href        // "https://example.com/path?q=1#frag"
url.scheme      // "https"
url.hostname    // "example.com"
url.pathname    // "/path"
url.search      // "?q=1"
url.hash        // "#frag"
url.origin      // "https://example.com"
```

Parsing returns `nil` for input the URL Standard rejects:

```swift
WebAddress("http://")     // nil
WebAddress("not a url")   // nil
```

### Relative resolution

```swift
let base = WebAddress("https://example.com/a/b/")!
WebAddress("../c", base: base)!.href   // "https://example.com/a/c"
```

### Editing a URL

The setters follow the URL Standard's setter steps; a value that fails to
parse leaves the URL unchanged.

```swift
var url = WebAddress("https://example.com/path")!
url.setPathname("/new")        // href "https://example.com/new"
url.setProtocol("http")        // scheme "http"
url.setHostname("example.org") // hostname "example.org"
```

### Query parameters

`SearchParams` is an ordered list of `application/x-www-form-urlencoded`
name/value pairs with the `URLSearchParams` operations.

```swift
let params = SearchParams("a=1&b=2&a=3")
params.get("a")        // "1"
params.getAll("a")     // ["1", "3"]
params.set("a", "9")   // description "a=9&b=2"
```

### Codable

`WebAddress` is `Codable`, encoding and decoding as the serialized href
string.

```swift
let data = try JSONEncoder().encode(WebAddress("https://example.com/x")!)
let decoded = try JSONDecoder().decode(WebAddress.self, from: data)
decoded.href   // "https://example.com/x"
```

### Foundation `URL` conversion

```swift
let url = WebAddress("https://example.com/y")!
url.foundationURL?.absoluteString          // "https://example.com/y"
WebAddress(foundationURL: url.foundationURL!)?.href  // "https://example.com/y"
```

## Performance

See `docs/PERF.md`. Run the benchmark with `swift run -c release Benchmark`;
`scripts/check.sh` runs it in full mode (`--quick` skips it).

## Conformance

The web-platform-tests URL suite, the UTS #46 `IdnaTestV2` table, and the
`setters_tests` / `urlencoded-parser` / `urlsearchparams-*` suites are vendored
and run by the test targets; `Tests/Conformance/expected-failures.txt` lists
the cases that still fail.