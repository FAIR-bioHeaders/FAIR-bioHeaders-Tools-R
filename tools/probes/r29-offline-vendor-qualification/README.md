# R #29 offline vendoring/build qualification (disposable fixture)

**Purpose:** Bounded qualification evidence for Tools-R #29 preparation (offline vendoring/build pattern).
**Not:** production FH wrapper, production binding scaffold/cutover, CRAN submission evidence.

## What it does

1. Vends extendr-api 0.9.0 deps (`cargo vendor --locked`) for the probe crate, packs `vendor.tar.xz`, records checksums.
2. Performs an offline install/build using the packaged vendor + `CARGO_NET_OFFLINE=true` + `--offline --locked` (Makevars), then runs R-native checks on installed package in an isolated lib.
3. Emits machine-readable receipts.

## Scripts / receipts

- `run-qualification.R` — Cargo-offline qualification (historical receipt preserved: `receipt.json`).
- `run-network-denial-qualification.R` — extends fixture: builds source-package candidate with committed lock+vendor archive, installs from fresh extraction in OS-level network-denied Linux namespace (unshare user+net), proves denial with attempted-network control, runs R-native checks and missing/corrupt archive controls. Writes `receipt-network-denial.json` and `out-network-denial/`.

## Run

```sh
cd tools/probes/r29-offline-vendor-qualification
Rscript run-qualification.R
Rscript run-network-denial-qualification.R   # Linux with unshare -Urn; fails closed if denial not enforceable
```

Requirements: R, rustup toolchain 1.85.0 + cargo, `jsonlite`, `shasum` (or equivalent). Network-denial qualification requires Linux `unshare --user --net --map-root-user`.

## Notes

- Vendoring phase allows network (to populate vendor cache/packaging); offline/network-denied phases enforce cargo offline mode and OS-level network denial as applicable.
- Historical `receipt.json` is preserved; new runs publish new receipts.
- Archive reproducibility is **NOT_CLAIMED** unless independent regeneration equality is demonstrated.
- This fixture reuses the R #28 probe test surface (raw bytes, NUL/non-UTF8, structured results, errors, cleanup, panic boundary, 2^53-1) to validate packaging/build flow and R-native installed checks.
