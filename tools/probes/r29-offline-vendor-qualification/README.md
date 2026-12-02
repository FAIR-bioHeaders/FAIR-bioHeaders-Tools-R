# R #29 offline vendoring/build qualification (disposable fixture)

**Purpose:** Bounded qualification evidence for Tools-R #29 preparation (offline vendoring/build pattern).
**Not:** production FH wrapper, production binding scaffold/cutover, CRAN submission evidence.

## What it does

1. Vends extendr-api 0.9.0 deps (`cargo vendor --locked`) for the probe crate, packs `vendor.tar.xz`, records checksums.
2. Performs an offline install/build using the packaged vendor + `CARGO_NET_OFFLINE=true` + `--offline --locked` (Makevars), then runs R-native checks on installed package in an isolated lib.
3. Emits machine-readable `receipt.json`.

## Run

```sh
cd tools/probes/r29-offline-vendor-qualification
Rscript run-qualification.R
# artifacts: receipt.json, out/install-offline.log, out/cargo-tree.txt, out/vendor.log, out/vendor-tar.log
```

Requirements: R (observed tested 4.6.2), rustup toolchain 1.85.0 + cargo, `jsonlite`, `shasum` (or equivalent) available.

## Notes

- Vendoring phase allows network (to populate vendor cache/packaging); offline phase enforces cargo offline mode and uses vendored sources only.
- This fixture reuses the R #28 probe test surface (raw bytes, NUL/non-UTF8, structured results, errors, cleanup, panic boundary, 2^53-1) to validate packaging/offline-build flow and R-native installed checks.
