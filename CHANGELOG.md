# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/), and the project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.1] - 2026-12-11

### Fixed

- The `pathname` setter no longer seeds a duplicate root segment for a
  non-special URL whose value starts with `/`. The path start state already
  produces the root from the value's own leading slash for those, so the
  seed added an extra empty segment that the URL serializer's `/.` rule then
  saw. This closes the last three `setters_tests.json` cases (pathname #8,
  #25, #27); `expected-failures.txt` is now empty and every conformance
  suite passes. Unit tests for each rule live in
  `PathnameSetterRuleTests`.

## [0.1.0] - 2026-12-11

Initial release.

### Added

- WHATWG URL Standard basic URL parser and serializer (`WebAddress`), with
  the full state machine: scheme, authority, host (IPv4/IPv6/domain), port,
  path (including `.`/`..` segments and the Windows drive-letter quirk),
  query, and fragment.
- Internationalized domain names via UTS #46 (IDNA mapping, NFC, Punycode,
  CheckHyphens/CheckBidi/CheckJoiners), held to the `IdnaTestV2` table.
- URLUtils setters (`protocol`, `username`, `password`, `host`, `hostname`,
  `port`, `pathname`, `search`, `hash`) re-parsing with the relevant state
  override, plus `origin`.
- `SearchParams`: an ordered list of `application/x-www-form-urlencoded`
  name/value pairs with the `URLSearchParams` operations (get, getAll, has,
  append, set, delete, sort, forEach) and synchronization with a URL's query.
- `WebAddress` is `Hashable`, `Sendable`, and `Codable` (as the serialized
  href string), with conversion to and from Foundation's `URL`.
- Conformance harness running the vendored web-platform-tests URL suite,
  `setters_tests`, `urlencoded-parser`, and `urlsearchparams-*` against the
  implementation, with an expected-failures list.
- Benchmark (`swift run -c release Benchmark`) and `docs/PERF.md`.