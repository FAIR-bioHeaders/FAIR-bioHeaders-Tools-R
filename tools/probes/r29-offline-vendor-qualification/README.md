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
- `run-reproducibility-qualification.R` — reproducibility extension: TWO independent clean builds (fresh `CARGO_HOME`, fresh staging, no inherited target/vendor state) regenerate `vendor.tar.xz` from the committed `Cargo.lock` and build the source package; documented deterministic normalization (GNU tar `--sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner --format=gnu`, then `xz -T1` / `gzip -n` as separate checked stages, fixed `Packaged:` replacement) must yield byte-identical vendor and source archives. Installs the second build's exact candidate under demonstrated network denial, runs the R-native checks, and adds tampered-vendor-checksum, tampered-source-tarball and pack-failure-propagation controls. Writes `receipt-reproducibility.json` and `out-reproducibility/`. Requires GNU tar, xz, gzip; fails closed otherwise.


The committed `receipt-network-denial.json` is historical evidence from the
pre-review harness. Its attempted-network control was affected by double shell
quoting and does not establish that a socket attempt executed. Preserve it as a
historical record; current qualification evidence must come from the corrected
workflow. The corrected script requires attempt/denial markers and a network
namespace identity different from the parent, in addition to the exit status.
The first corrected Linux run at `3b167ac` passed all 30 checks:
[run 47125047845](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/actions/runs/47125047845),
artifact `r29-network-denial-qualification`. Command transport regression tests
cover both namespace modes; they use wrappers and do not claim OS isolation.

## Run

```sh
cd tools/probes/r29-offline-vendor-qualification
Rscript run-qualification.R
Rscript run-network-denial-qualification.R   # Linux with unshare -Urn; fails closed if denial not enforceable
Rscript run-reproducibility-qualification.R  # GNU tar + xz + gzip; Linux netns for denial; fails closed otherwise
```

Requirements: R, rustup toolchain 1.85.0 + cargo, `jsonlite`, `shasum` (or equivalent). Network-denial qualification requires Linux `unshare --user --net --map-root-user`.

## Notes

- Vendoring phase allows network (to populate vendor cache/packaging); offline/network-denied phases enforce cargo offline mode and OS-level network denial as applicable.
- Historical `receipt.json` is preserved; new runs publish new receipts.
- Archive reproducibility is **NOT_CLAIMED** unless independent regeneration equality is demonstrated. The reproducibility extension demonstrates byte-identical vendor/source archives from two independent clean builds on the recorded platform only; raw `R CMD build` outputs embed `Packaged`/gzip timestamps and are not claimed identical — the qualified source archive is the documented deterministic normalization, and the installed candidate is exactly those bytes. Other platforms remain NOT_RUN.
- This fixture reuses the R #28 probe test surface (raw bytes, NUL/non-UTF8, structured results, errors, cleanup, panic boundary, 2^53-1) to validate packaging/build flow and R-native installed checks.
