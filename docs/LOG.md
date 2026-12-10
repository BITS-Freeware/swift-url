# Log

Historical one-line-per-push log, moved from STATUS.md to keep it under the
60-line limit. Newest entries are at the top.

- 2026-12-10: S2 non-special no-host `/.` prefix fix. Added `Serializer.hrefPath`
  (emits `/.` before the joined path for non-special URLs with no host whose
  path has >2 segments and first two empty) used only by `serialize`; the
  `pathname` accessor keeps the plain `path` join. Pruned 8 expected-failures
  (#684/#685/#686/#687/#688/#689/#694/#914). 672/243, 0 unexpected.
- 2026-12-08: file-host "localhost" → empty-host quirk in .fileHost (EOF and
  path/?/# branches). Pruned 7 expected-fails (#128/#129/#130/#582/#588/#589/#636).
  647/268, 0 unexpected. Pushed 9c4d390.
- 2026-12-08: replaced stale `scheme-mismatch` reasons in expected-failures.txt
  for #44/#59/#60/#61/#266/#268/#356/#357. Baseline 640/275, 0 unexpected. Pushed 03b0a47.
- 2026-12-08: two missing-scheme .scheme state-flow attempts regressed
  (589/326, 23 unexpected-pass / 74 unexpected-fail); both reverted. Baseline 640/275.
- 2026-12-08: .fileHost Windows-drive-letter quirk (keep buffer, .path). 647/268, 0 unexpected.
- 2026-12-07: file:// states rewritten per spec (.file/.fileSlash/.fileHost +
  drive-letter). 640/275, 0 unexpected; expected-failures pruned by 30.
- 2026-12-07: non-special-path fix (scheme branch `//` check off-by-2) regressed
  74 unexpected-fail; reverted. Baseline 640/275.
- 2026-12-06: explicit file: routed through .file/.fileSlash; baseline unchanged.
- 2026-12-06: .file/.fileSlash re-read input in path state instead of seeding
  buffer string; 610/305. Pushed 9bd35fb.
- 2026-12-06: explicit-scheme file branch bypasses .file (routes to .path,
  skipping drive-letter/localhost). Root cause of file:// cluster; needs a
  spec-grounded multi-state rewrite.
- 2026-12-06: file-host-state drive-letter branch structurally wrong; not patched.
- 2026-12-06: file:// explicit-branch rewrite attempts regressed (601/314, 3
  unexpected-fail); reverted. Baseline 604/311.
- 2026-12-06: specialAuthorityIgnoreSlashes + specialRelativeOrAuthority
  else-branch regressed 604→569; reverted.
- 2026-12-06: baseline re-verified 604/311; STATUS pushed (cacc885).
- 2026-12-06: file:// Windows-drive-letter and non-special slash-path clusters
  remain the next spec-grounded targets.
- 2026-12-05: fixed .path state in Parser.swift (was missing entirely). 65
  urltestdata cases newly pass; expected-failures.txt 543 → 478.
- 2026-12-05: non-special scheme authority serialization (missing `//`).
  604/915 (was 555); 49 previously-expected failures now pass.
- 2026-12-05: fixed #37/#39/#40/#106/#107/#108/#109/#254/#255/#361/#363 (11
  cases). Root cause: .relativeSlash special-scheme branch sent bare `/`/`/X`
  to .authority and never cleared url.path.
- 2026-12-05: tested explicit-scheme base-component reuse — regression
  (440/475, 55 unlisted unexpected-fail); reverted, explicit-scheme reset stays.
- 2026-12-05: fixed explicit-scheme absolute-URL handling (ca68999).
- 2026-12-05: strip tab/LF/CR from input; 555/915 passing; pushed b29af32.
- 2026-12-05: relative-slash special-branch fix; 543/915; pushed c686889.
- 2026-12-05: forbidden-host fix; 532/915; pushed 1ca32d6.
- 2026-12-04: M2 parser + serializer landed (82352f4); CI red (expected-failures
  still M1 baseline). Regenerated list (ef46337): urltestdata 372/915, 0 unexpected.
- 2026-12-03: M1 done — IPv4/IPv6 parser+serializer, forbidden host code points,
  opaque hosts. 26 unit tests green; percent-encoding.json 7/7.
- 2026-12-03: M0 done — check.sh, CI, vendored WPT + IDNA oracles, conformance
  harness, expected-failures.txt (711 lines). Starting counts recorded.
- 2026-12-03: fixed red M0 CI (run 47202881509): dropped swift-actions/setup-swift@v2
  in favor of runner's preinstalled Swift (ADR-0001).
- 2026-12-03: repository set up with README, AGENTS, ROADMAP and STATUS.
