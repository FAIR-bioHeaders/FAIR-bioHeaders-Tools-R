# R29 Alpine/musl runtime acceptance (repo-owned, reproducible)

Repeatable build + installed acceptance of the R package on **Alpine/musl,
native linux/arm64** — the runtime primary selected by David 2026-12-17
([#29 receipt](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/29#issuecomment-7817540794)).
The Debian slim (glibc) lane remains the measured fallback with its own
receipts; its hashes are kept separate and are **not** interchangeable with
this lane (a glibc binding is never copied into a musl runtime).

Availability correction (2026-12-08): Alpine 3.22 community **does** ship R —
under the uppercase package names `R` and `R-dev` (R-4.5.0-r0). The original
Dec-7 "Alpine has no R" finding was a lowercase `apk add r` probe error and
was superseded; the failed-probe history is preserved in
`issue-review/r29-linux-runtime-20261208/` with its correction file beside it.

## Layout

| file | role |
|---|---|
| `Dockerfile` | multi-stage: `builder` (R-dev + rust/cargo, offline vendored engine build) → `runtime` (R + installed library only) → `test` (adds testthat + harness) |
| `verify-and-build.sh` | builder stage: verifies the vendored lane, builds and installs the exact source package with `CARGO_NET_OFFLINE=true cargo ... --offline --locked` inside `R CMD INSTALL` |
| `verify-vendor.R` | checks `PROVENANCE-RUST.json` manifest digests against BOTH the git objects and the exported working tree, plus `vendor.tar.xz`/`Cargo.lock` against the registry (core-v0.4.0 `23c2ccd198e709fbb948fc013074647234409766`; ABI unchanged) |
| `run-runtime-qual.sh` | test stage: executes the packaged shared harness `tools/probes/r29-windows-qualification/run-native-check.R` (cases `vectors`, `registration`, `loadunload`, `missing`) outside any checkout, in a space-containing cwd, from the source TARBALL only — then the packaged testthat suite |

## Reproduce

```bash
# from the repository root, on a native linux/arm64 host (Apple Silicon
# containers without emulation included; x86_64 is NOT claimed from this lane)
docker build -f tools/containers/r29-alpine/Dockerfile --target test \
  -t r29-alpine:local .
docker run --rm r29-alpine:local            # prints the qual transcript
```

Required markers in the transcript (the CI job asserts them):

- `VENDOR-OK` (builder) and `BUILDER-OK`
- `TOOLCHAIN-ABSENT-IN-RUNTIME` — no `cargo`/`rustc`/compilers in the runtime
- `CHECK vectors|registration|loadunload|missing: subprocess OK` → 4 executed,
  0 skipped (success and failure are both real: `missing` asserts the
  installed-package refusal when the shared library is absent; `loadunload`
  exercises unload/reload)
- `TESTTHAT totals: ... failed 0` with the executed/skipped counts printed
- `RUNTIME-QUAL-OK`

Pins: base image `alpine:3.22@sha256:49340b346798875b5592e5d420241f2f9cfba5f47e62ebb1446a1b34734e898f`
(index digest; linux/arm64 manifest `sha256:e233f2058b0628266762f745a2c17e623b418e0090f47d223909d1f9a7d4367e`
at commit time). The apk layer resolves `R`/`R-dev` 4.5.0-r0, rust/cargo
1.87.0-r1 and musl 1.2.5 on that pinned base. R-package dependencies from
CRAN (jsonvalidate and its V8/Rcpp/curl chain; testthat in the test stage)
are built from source in the BUILD stages — Alpine ships no CRAN companion
packages; the offline claim belongs to the vendored Rust lane and is
unaffected.

## Measured reference identities (2026-12-08 lane, base `a2b97a5`)

| artifact | value |
|---|---|
| source package | `FAIRbioHeadersTools_0.1.0.tar.gz` 13,346,824 B `4f9421efa8774f0d14a01aad271e4cd7f0f8d0d2a1cd45d567602a4b3bf43c0d` |
| runtime image | `sha256:2f6b236b5b94…`, 274,355,002 B (~47% below the 516 MB Debian fallback) |
| checks | 4/4 executed, 0 skipped; testthat 1285 passed / 0 failed / 0 skipped |

Rebuild variation is expected and recorded rather than hidden: an earlier
Dec-8 build produced a different tarball/`.so` (13,346,580 B `7beb6a07…`,
`.so 7c6487fb…`; a further `.so` variant `3f0a2a60…`) with the same verified
vendor lane and identical check outcomes. Digest equality is therefore
claimed per-build via the receipt files, not across builds.

## Rollback (disposable local tags only; no registry involved)

```bash
docker tag r29-alpine:local r29-alpine:rollback-1
docker build -f tools/containers/r29-alpine/Dockerfile --target test -t r29-alpine:local .   # rebuild or revert commit
docker run --rm r29-alpine:rollback-1    # previous accepted image still qualifies independently
```

## Known limits / separately-owned items

- This lane proves **linux/arm64/musl** installed behavior only; no amd64 or
  other-libc extrapolation is made from it.
- **Shared base image not yet available:** the December 2026 container plan
  (Tools #210) expects language images to derive from a digest-pinned shared
  core *image* owned by FAIR-bioHeaders-Tools. No published Alpine core image
  exists yet (the only published container, `ghcr.io/fair-bioheaders/fair-bioheaders`,
  is the transitional Python application image; `#215` core-alpine candidates
  are unpushed local tags). This recipe therefore builds the vendored core
  inside the builder from `src/rust/` — functionally the same pinned source
  lane — and switching the runtime derivation to a published shared core base
  is a named prerequisite for Tools #210/#215 owners, not a silent substitution.
- Registry push, CRAN submission and the wider #28 semantic replacement stay
  separate lanes.
