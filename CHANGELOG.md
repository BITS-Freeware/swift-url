# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/), and the project adheres to
[Semantic Versioning](https://semver.org/).

## [Unreleased]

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