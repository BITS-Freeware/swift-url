# Performance

Recorded with `swift run -c release Benchmark` on the development Mac.

## Parse + serialize `urltestdata.json` (915 URLs) x 1,000

- 3.533 s total, 0.003533 s per pass
- 258,990 URLs/s

## Generated list of 100,000 realistic URLs

- 1.016 s
- 98,415 URLs/s

The generated list varies five templates (host, path, query, fragment,
userinfo, port, IPv4, IDNA) across 100,000 URLs. The `urltestdata.json`
figure is the conformance corpus parsed and re-serialized end to end.

Re-run with `swift run -c release Benchmark`; the numbers above are the
values recorded when M6 landed.