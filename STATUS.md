# Status

- **Current milestone:** M5 (Query parameters) — SearchParams type landed; the WPT `urlsearchparams-*`/`urlencoded-parser` harness wiring is the remaining M5 gate
- **Last done:** `SearchParams` with get/getAll/has/append/set/delete/sort/forEach/count/toString + sync(to:)/apply(to:) to a WebAddress query; sort uses UTF-16 code-unit order; 11 unit tests green. Pushed 724e529. M4 setters at 281/284 (3 pathname cases listed).
- **Blocked on:** nothing.
- **Next step:** M5 — wire the vendored `urlsearchparams-*.any.js` and `urlencoded-parser.any.js` into the conformance harness against `SearchParams`; then M6 (benchmark) and M7 (docs + v0.1.0).

## M0 starting pass counts (2026-12-03)

Baseline recorded at M0 completion; the harness fails on any
unexpected-pass, so the expected-failure list only ever shrinks.

| Suite | Passed | Total |
|---|---|---|
| percent-encoding.json | 7 | 7 |
| toascii.json | 19 | 87 |
| urltestdata.json | 275 | 915 |

`IdnaTestV2.txt` (Unicode UTS #46 v18.0.0) is vendored but not yet wired
into the harness; it is exercised once M3 implements ToASCII/ToUnicode.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-11: M4 setters state-override form; setters_tests 242/284 (42 listed), 0 unexpected.
- 2026-12-11: IdnaTestV2 harness, 2328 applicable lines pass; pushed 6f8acbe.
- 2026-12-11: urltestdata 915/915 (empty expected-failures); empty-authority slash runs + file root-path seed; pushed 4c56806.
- 2026-12-11: IDNA code-point label split + checksEnabled; toascii 87/87, urltestdata 909/915; pushed b4f19a0.
- 2026-12-11: M3 CheckBidi + CheckJoiners; toascii 87/87, urltestdata 909/915; pushed 2b5c9f8.
- 2026-12-11: M3 IDNA ToASCII (mapping table, NFC, Punycode, domain parser); urltestdata 909/915, toascii 84/87; expected-failures pruned by 63; pushed 515ca55.
- 2026-12-11: H1 trailing hyphen kept; 892/915, 0 unexpected; pushed 2658ffc.
- 2026-12-11: R1 complete (relative slash, scheme-relative authority, slash collapsing); 784/131, 0 unexpected; expected-failures pruned by 11; pushed 1d42b22.
- 2026-12-11: R2 non-special scheme path-or-authority + opaque path states; 769/146, 0 unexpected; expected-failures pruned by 28; pushed 4ee73f2.
- 2026-12-11: R1 partial (special authority slashes/ignore-slashes states); 741/174, 0 unexpected; expected-failures pruned by 4; pushed f0fafd7.
- 2026-12-10: P1 path state `.`/`..` segments; 737/178, 0 unexpected; expected-failures pruned by 12; pushed a314b44.
- 2026-12-10: T1 searchParams serialization + T2 blob: origin; 725/190, 0 unexpected; expected-failures pruned by 8; pushed 3dd22bc.
- 2026-12-10: F1 file: extra empty path segment (file host pointer convention); 717/198, 0 unexpected; expected-failures pruned by 45; pushed 1286594.
- 2026-12-10: S2 non-special no-host `/.` prefix fix (Serializer.hrefPath); 672/243, 0 unexpected; expected-failures pruned by 8.
- 2026-12-08: file-host "localhost" → empty-host quirk in .fileHost; 647/268, 0 unexpected; pushed 9c4d390.
- 2026-12-08: .fileHost Windows-drive-letter quirk; 647/268, 0 unexpected.
- 2026-12-07: file:// states rewritten per spec (.file/.fileSlash/.fileHost + drive-letter); 640/275, 0 unexpected; expected-failures pruned by 30.
- 2026-12-06: .file/.fileSlash re-read input in path state; 610/305; pushed 9bd35fb.
- 2026-12-05: fixed .path state (was missing entirely); 65 cases newly pass; expected-failures 543 → 478.
- 2026-12-05: non-special scheme authority serialization (missing `//`); 604/915 (was 555).
- 2026-12-05: fixed #37/#39/#40/#106/#107/#108/#109/#254/#255/#361/#363 (11 cases).
- 2026-12-04: M2 parser + serializer landed (82352f4); regenerated expected-failures (ef46337): 372/915, 0 unexpected.
- 2026-12-03: M1 done — IPv4/IPv6 parser+serializer, forbidden host code points, opaque hosts.
- 2026-12-03: M0 done — check.sh, CI, vendored WPT + IDNA oracles, conformance harness.

Full history in `docs/LOG.md`.
