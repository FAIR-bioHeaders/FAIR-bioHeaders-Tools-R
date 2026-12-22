# R offline vendoring/build and candidate-artifact preparation (Tools-R #29)

**Status:** preparation/planning evidence package. Not a production binding scaffold/cutover, not CRAN submission, not package release.
**Agent:** Veronica (Iceman Contributor Free, opencode-go) | **Family:** Iceman
**Date:** 2026-12-02
**Owning issue:** [FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#29](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/29)
**Related:** [R #28](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/28) (accepted extendr direction, qualification), [R #31](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/31) (CRAN planning), [Tools #210](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools/issues/210) / [Tools #205](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools/issues/205).

## G1 / scope boundary

> **Tools #259 note:** Tools #259 (Alpine runtime-container candidate) is merged but has post-merge repair findings; successor [Tools #262](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools/pull/262) was inspected (OPEN at inspection time) and is not relied upon for R support claims. This prep does not claim Alpine/R musl support from cross-compilation or the macOS probe.

G1 remains **gated/pending** for production R wrapper implementation/cutover (Tools #209/#208/#207 decisions; R #28/#29 comments). This package provides bounded preparation evidence: identities, vendoring strategy, disposable offline-build qualification, native R installation/loading/resource/error-boundary checks on a disposable fixture, matrix, and candidate-artifact/provenance/handoff requirements. It does **not** implement the production FH wrapper, does **not** change package defaults, does **not** retire current C/V8/jsonvalidate responsibilities, and does **not** claim CRAN acceptance or Alpine support.

## 1. Exact Rust/R/source/dependency identities and reproducible vendoring strategy

### 1.1 Current observed R package identities (source of truth: this repo)

| Field | Current observed value | Source |
|---|---|---|
| Package | `FAIRbioHeadersTools` 0.1.0 | `DESCRIPTION` |
| License | `MPL-2.0 | file LICENSE` | `DESCRIPTION`, `LICENSE` |
| Current compilation | C99 vendored SHA-512/256 + zlib gzip reader; `NeedsCompilation: yes`; `SystemRequirements: C99 ...; zlib` | `DESCRIPTION`, `src/Makevars` |
| Current schema validation | `jsonvalidate` (>= 1.5.0) / V8 / AJV; R-native primary acceptance in CI | `DESCRIPTION`, `.github/workflows/build.yml` |
| Current CI matrix (observed) | `ubuntu-latest`, `macos-latest`, R `release`, R CMD check --as-cran, BH_MIN_TESTS=1000, no foreign toolkit in primary job | `build.yml` |

### 1.2 Accepted future extendr/Rust identities (preparation target, not implemented)

| Field | Preparation identity / rule | Status |
|---|---|---|
| Binding route | **extendr** over safe Rust API; thin adapter; no R C-ABI handshake; no FH parsing/selection/digest/rule logic in R | ACCEPTED direction (R #28 comment 7173762660, Tools #207 decision 7) |
| Rust toolchain qualification baseline | Rust 1.85.0 explicitly compiled for R #28 qualification probe; extendr-api/macros/ffi 0.9.0 (crate-declared rust-version 1.71, MSRV alone insufficient) | OBSERVED in R #28 probe; production pin to be fixed by Tools #210/core-v* + R #29 |
| Engine source pin | Immutable engine source copy from a `core-v*` tag with provenance file; exact vendored engine version is the pin (no ABI handshake) | PROPOSED baseline (Tools #210 §1-2, R #29 comment 7172863712) |
| Vendored Rust crates | `src/rust/vendor.tar.xz` produced by `cargo vendor --locked`; includes extendr crates and transitive deps; offline build only | PROPOSED baseline |
| Build mode | `cargo +<pinned> build --offline --locked -j 2 --release --lib` (or project-approved equivalent); `CARGO_NET_OFFLINE=true`; Cargo fetches constrained (Cargo-offline mode, not OS-level network isolation proof) | PROPOSED baseline |
| configure/configure.win | Find cargo/rustc (including `~/.cargo/bin`), print versions, verify MSRV/pin, fail clearly; never download crates/install Rust | PROPOSED baseline |
| SystemRequirements (future) | `Cargo (Rust's package manager), rustc (>= 1.85)` plus accurate C compiler/zlib as still needed | PROPOSED baseline; must match actual final package |
| DESCRIPTION authorship | Vendored crate authorship and licenses recorded per CRAN Rust policy; preserve MPL-2.0 | file LICENSE and provenance split | PROPOSED/REQUIRED |
| Provenance | Record core tag/commit, crate versions, Cargo.lock SHA-256, vendor.tar.xz SHA-256, rustc/cargo versions, target, build flags, generator command | REQUIRED for candidate artifact |

### 1.3 Reproducible vendoring strategy (preparation recipe)

The disposable qualification fixture at `tools/probes/r29-offline-vendor-qualification/` demonstrates the pattern. Production application is G1-gated and must use the real pinned core source.

1. **Pin inputs:** select exact Rust toolchain, exact extendr crate versions, exact core `core-v*` tag/commit, and record in a provenance file. Generate/commit `Cargo.lock` (`cargo generate-lockfile`/`cargo update -p ... --precise ...` as needed).
2. **Vendor (network allowed in this phase only):** `cargo +1.85.0 vendor --locked --manifest-path src/rust/Cargo.toml src/rust/vendor`. Capture vendor output/config. Store `src/rust/vendor-config.toml` with `source.crates-io` replaced by `vendored-sources` directory `vendor`.
3. **Package vendor:** `tar -C src/rust -cJf src/rust/vendor.tar.xz vendor`. Record SHA-256 of `Cargo.lock`, `vendor.tar.xz`, and provenance metadata.
4. **Offline build (Cargo offline mode):** extract vendor tarball into build src, copy `vendor-config.toml` to `.cargo/config.toml`, set `CARGO_HOME` to clean build-local dir, set `CARGO_NET_OFFLINE=true`, build with `cargo +1.85.0 build --offline --locked --release --lib --manifest-path src/rust/Cargo.toml --target-dir <target>`. This constrains Cargo dependency resolution/fetches; it does **not** prove OS-level network isolation of build scripts, R, or compiler subprocesses. Stronger OS-network-denied qualification is NOT_RUN in this prep slice unless separately executed and documented with controls.
5. **R package build/install:** `R CMD INSTALL`/`R CMD build` use Makevars/configure that enforce offline/locked build; no crate download/install Rust. Candidate artifact receipts record all identities and hashes.
6. **Audit:** verify vendor tarball contains expected crates; verify `cargo metadata --offline --locked` resolves; verify Cargo offline markers in logs (OS-level network denial NOT_RUN unless separately controlled); verify installed package loads and native checks pass; verify negative controls fail closed.

## 2. Cargo-offline vendoring/build qualification (disposable fixture)

**Fixture:** `tools/probes/r29-offline-vendor-qualification/` (disposable; reuses minimal extendr probe code, not FH wrapper).
**Receipt:** `tools/probes/r29-offline-vendor-qualification/receipt.json` (machine-readable, R-native generated).
**Run:** `Rscript tools/probes/r29-offline-vendor-qualification/run-qualification.R`

This is **Cargo-offline qualification**: Cargo dependency resolution/fetches are constrained by `CARGO_NET_OFFLINE=true` and `cargo --offline --locked`. It is **not** OS-level network isolation. Build scripts, R, or compiler subprocesses are not proven network-denied by these flags; no OS-level network-denial control was executed. Stronger OS-network-denied qualification is **NOT_RUN**.

Qualification phases:

| Phase | Network | Enforcement | Evidence |
|---|---|---|---|
| Vendor | allowed | `cargo vendor --locked` produces/validates `vendor/`, `vendor.tar.xz`, `vendor-config.toml`; committed `Cargo.lock` preserved (never regenerated); SHA-256 recorded | receipt `phases.vendor` |
| Cargo-offline install/build | Cargo offline mode | `CARGO_NET_OFFLINE=true` env + Makevars `cargo ... --offline --locked`; clean build-local CARGO_HOME/TARGET_DIR/VENDOR_DIR per build; packaged `vendor.tar.xz` extracted (not pre-extracted rust/vendor dir); source build caches cleared before install | receipt `phases.offline_install`, install log markers |
| R-native checks | local | installed package loaded from isolated lib; required case identities enforced fail-closed; missing/duplicate/zero/incomplete cases cannot produce PASS | receipt `tests`/`summary` |
| Negative controls | local | missing archive fails, corrupt archive fails, summary fail-closed controls (zero/single/duplicate/missing/one-failure => FAIL) | receipt `tests`/negative controls |

Observed result (repaired harness, local aarch64-apple-darwin23, R version 4.6.2 (2026-10-29), rustc 1.85.0 (4d91de4e4 2025-02-17)): **26/26 PASS** (`receipt.json`, finished 2026-12-02T16:52:24Z). Required test identities are enforced fail-closed (missing/duplicate/zero/incomplete cannot PASS); negative controls confirm missing/corrupt archive fail and summary accounting is fail-closed. Packaged `vendor.tar.xz` was consumed (`offline_install_used_packaged_archive`), source caches were cleaned before install and Makevars cleaned build-local target/cargo/vendor. Cargo lock preserved (SHA-256 `cf2a722ee661ac80f6701d833ecc0b02f631a545b9e271f75461aaa03ec9b1ab`). OS-level network isolation is **NOT_RUN** for this Cargo-offline-only run (see §2b for the network-denied source-package installation extension). The fixture validates bounded Cargo-offline vendoring/build flow and R-native installed-package checks; it does **not** validate FH semantics, production core parity, G1 completion, CRAN readiness, or broad platform support.

## 2b. Network-denied source-package installation qualification (disposable fixture, extension)

**Script:** `tools/probes/r29-offline-vendor-qualification/run-network-denial-qualification.R`
**Receipt:** `tools/probes/r29-offline-vendor-qualification/receipt-network-denial.json` (new; historical `receipt.json` preserved)
**CI:** `.github/workflows/r29-network-denial-qualification.yml` (native ubuntu-latest Linux; no emulation claim)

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


This extension qualifies a clean source-package installation under **actual OS-level network denial**:

1. **Online preparation:** vendor deps (if needed) with committed `Cargo.lock` preserved; build exact source-package candidate (`R CMD build`) containing committed lock and packaged `vendor.tar.xz`; record SHA-256 identities.
2. **Network-denial control:** inside `unshare --user --net --map-root-user` (Linux user+network namespace, loopback only), attempt external TCP connection; control must fail. Cargo offline flags alone are insufficient evidence.
3. **Fresh extraction/install:** extract source tarball to clean dir; clean Cargo home/target state; install via `R CMD INSTALL --no-test-load` inside the same network-denied namespace with `CARGO_NET_OFFLINE=true` + `--offline --locked`.
4. **R-native checks:** execute installed-package checks (same raw/NUL/non-UTF8, structured/error/cleanup/panic/boundary surface) against the network-denied install with required-name/count/outcome enforcement.
5. **Negative controls:** missing archive fails; corrupt archive fails; summary fail-closed (zero/single/duplicate/missing/one-failure => FAIL).

**Evidence boundaries:** native Linux CI execution is distinguished from emulation. Windows/Alpine/musl/other untested combinations are NOT_RUN/unsupported. This is packaging-mechanism evidence, not production-wrapper, CRAN, or broad platform acceptance. G1 remains gated.

**Archive reproducibility:** vendor tarball bytes are **NOT_CLAIMED** reproducible in this run. `cargo vendor`/tar output may be environment-sensitive; no independent regeneration equality is demonstrated. Any future deterministic-archive claim requires independent regeneration equality evidence. See §2c for the reproducibility extension that demonstrates such equality under a documented deterministic normalization.

## 2c. Reproducible-archive qualification (disposable fixture, extension)

**Script:** `tools/probes/r29-offline-vendor-qualification/run-reproducibility-qualification.R`
**Receipt:** `tools/probes/r29-offline-vendor-qualification/receipt-reproducibility.json` (new; historical `receipt.json` and `receipt-network-denial.json` preserved unchanged)
**CI:** `.github/workflows/r29-reproducibility-qualification.yml` (native ubuntu-latest Linux; no emulation claim)

This extension makes the packaging fixture **reproducible and independently verifiable**:

1. **Recorded inputs:** full SHA-256 manifest of the committed `probe-pkg` tree, committed `Cargo.lock` digest, and exact toolchain identities (R, rustc/cargo 1.85.0, GNU tar, xz, gzip, platform).
2. **Two independent clean builds:** each with fresh `CARGO_HOME`, fresh staging, no inherited target/vendor state. `cargo vendor --locked` regenerates vendored sources from the committed lock (the committed `vendor.tar.xz` is excluded from staging and preserved untouched); lock preservation is verified before/after.
3. **Deterministic normalization (documented recipe):** vendor archive = GNU tar `--sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner --format=gnu` to a temporary tar, then `xz -T1` compression; source archive = `R CMD build` output, extracted, `Packaged:` DESCRIPTION line replaced with the fixed recorded value (`Packaged: 1970-01-01 00:00:00 UTC; r29-reproducible-fixture`), all mtimes set to epoch 0, repacked with the same GNU tar flags then `gzip -n`. Packing is two-stage: tar and compressor exit statuses are checked separately and compression runs only after tar succeeds, so a tar failure cannot be masked by a successful compressor (a dedicated negative control enforces this). Raw `R CMD build` outputs embed current-time `Packaged`/gzip header timestamps (R 4.6.2 observed; `SOURCE_DATE_EPOCH` not honored for `Packaged`) and are **not** claimed identical; the qualified source archive is the deterministic normalization, and the installed candidate is exactly those bytes.
4. **Byte-identity requirement:** both vendor archives and both normalized source archives must be SHA-256-identical across the two builds; vendor per-file content manifests must also match. CI independently recomputes digests of the actual archive bytes and compares them with the receipt.
5. **Network-denied install of the second build's exact candidate:** fresh extraction, clean Cargo home/target, attempted-network control in a distinct network namespace (same corrected transport as §2b), `R CMD INSTALL` inside the denial, packaged-archive/offline-flags/clean-build markers required.
6. **R-native checks:** the same 16-check installed-package surface with required-name/count/outcome enforcement.
7. **Artifact-corruption and accounting controls:** missing archive fails with expected diagnostic; corrupt archive fails extraction; a single flipped byte inside a vendored crate file (valid xz, changed content) must fail the install with a cargo checksum error; a flipped byte in the source tarball must be detected by digest mismatch AND fail extraction; a failing tar stage must propagate (not be masked by a successful compressor); summary fail-closed (zero/single/duplicate/missing/one-failure => FAIL).

**Evidence boundaries:** byte-identity and network-denied installation are demonstrated only for the platform/toolchain recorded in the receipt (native Linux CI). macOS local runs without a network namespace fail closed on the denial-required tests; other platforms remain NOT_RUN. This is packaging-mechanism evidence only: no production FH binding before G1 and explicit authorization, no dependency retirement, no CRAN submission or publication.

## 3. Native R checks of installation/loading and relevant artifact/resource/error boundaries

The disposable qualification runs R-native checks through the installed probe package in an isolated library (outside source tree):

- **Installation/loading:** `R CMD INSTALL --no-test-load --library=<isolated>` status 0; package loads via `library(..., lib.loc=...)`.
- **Raw bytes / embedded NUL / non-UTF8:** raw roundtrip, embedded NUL preserved, non-UTF8 raw bytes preserved, structured byte-report.
- **Structured results:** typed success/error-as-data results.
- **Error conversion:** Rust `Result::Err` -> R error condition.
- **Cleanup/resource boundary:** Rust `Drop` marker observed on success and error paths.
- **Panic boundary:** intentional panic converted to R error; process continues. Not claimed as abort/OOM containment.
- **2^53-1 boundary:** exceeds/within classification; lossless string path; no silent rounding.

Production R #29 acceptance will require the same classes of checks against the real installed binding/artifact, plus R CMD check --as-cran, conformance/provenance/count/receipt guards, and platform-matrix evidence per G1/#208.

## 4. Current-versus-proposed OS/CPU/libc/R/core matrix

This matrix is factual where observed and explicitly proposed/NOT_RUN otherwise. No untested cell is a support claim.

| Dimension | Current observed (native C package) | Proposed future (extendr + vendored Rust core) | Status / evidence required |
|---|---|---|---|
| R versions | R release in CI; `testthat >=3`, Roxygen 8.1.0 config | R release floor TBD by actual support policy; R 4.x compatibility to be measured | CURRENT observed; PROPOSED needs matrix evidence |
| OS/CPU (CI observed) | `ubuntu-latest` (x86_64 Linux), `macos-latest` (aarch64/x86_64 as runner provides) | Same minimum target set initially; expand only with evidence | CURRENT observed in `build.yml`; PROPOSED NOT_RUN until executed |
| Windows | `Makevars.win` exists; zlib linkage; no Windows CI job observed in build.yml | Tier 3 until R-native acceptance passes; Rtools45 does not bundle Rust | CURRENT: source has Makevars.win, no CI evidence; PROPOSED: NOT_RUN/Tier 3 |
| Alpine/musl | Not claimed for R package; no R-native Alpine evidence | Tier 3/unsupported until native installed-package runtime evidence exists. No claim from cross-compilation or macOS probe. Tools #259 C static archive does not imply extendr/R support. | NOT_RUN / unsupported |
| libc | glibc/macOS system libc in observed CI | glibc/musl split must be measured separately; staticlib vs cdylib implications differ for extendr packaging | NOT_RUN for musl |
| Core/binding | C99 + zlib + V8/jsonvalidate | extendr adapter + vendored Rust core staticlib linked into package .so; no fh-ffi for R; exact vendored engine pin | PROPOSED, G1-gated |
| Cargo-offline build | Not applicable (no Rust deps) | `cargo vendor --locked` + `--offline --locked` + CARGO_NET_OFFLINE=true; Cargo fetches constrained; stronger OS-network isolation NOT_RUN unless separately evidenced | Qualification fixture PASS on observed host (Cargo-offline mode only); production NOT_RUN |
| R CMD check --as-cran | PASS in CI (no WARNING gate enforced) | Required on candidate artifacts/platforms; notes/warnings/errors evidenced | CURRENT observed; PROPOSED required per candidate |

## 5. Source/binary candidate contents, notices/provenance, upgrade/rollback and CRAN #31 handoff

### 5.1 Source candidate contents (future, preparation checklist)

- R package source: `R/`, `man/`, `tests/`, `inst/`, `src/` (R/C entrypoints as needed), `tools/` as policy allows, `DESCRIPTION`, `NAMESPACE`, `LICENSE`, `README`.
- Rust sources: `src/rust/` with pinned `Cargo.toml`, `Cargo.lock`, Rust source for extendr adapter and/or vendored core copy as approved by Tools #210 layout.
- Vendoring: `src/rust/vendor.tar.xz` (or approved equivalent), `src/rust/vendor-config.toml`; no live crates.io fetch at install time.
- Provenance: `inst/provenance/` or documented file with core tag/commit, Cargo.lock SHA-256, vendor tarball SHA-256, rustc/cargo versions, build flags, generation command/date/agent.
- Notices: `LICENSE` (MPL-2.0 | file LICENSE provenance split preserved), third-party Rust crate licenses/authorship in `DESCRIPTION` Authors@R/inst/AUTHORS/NOTICE as required by CRAN Rust policy; preserve existing USDA/public-domain notices.

### 5.2 Binary candidate contents

- Installed shared object(s) with statically linked Rust/extendr/core objects as produced by approved build; no separate fh-ffi ABI handshake.
- R metadata/help/db; installed test artifacts only as appropriate.
- Provenance/NOTICE files installed where appropriate.

### 5.3 Upgrade/rollback

- **Upgrade:** candidate replaces prior package version only after R-native installed-package acceptance, R CMD check --as-cran, count/provenance/receipt guards, and platform evidence. Document core-v* pin, crate lock, and compatibility.
- **Rollback:** retain prior accepted source/binary artifacts and provenance; rollback by reinstalling prior known-good artifact. Do not overwrite provenance. If a candidate fails CRAN/runtime checks, do not claim publication/support.
- **Compatibility guard:** exact vendored engine version is pin; R package version, core version, and bundle/schema identities reported at runtime.

### 5.4 CRAN #31 handoff requirements

This prep package does not satisfy R #31. Handoff to R #31 requires:

- Maintainer/contact/author responsibilities confirmed (no invented owner consent).
- CRAN Rust policy compliance evidence: offline vendored sources, SystemRequirements, no install/runtime network downloads, dependency/license notices, supported check platforms.
- `DESCRIPTION`/LICENSE/provenance split accurate; third-party notices complete.
- R-native checks from clean installed candidate: R CMD check --as-cran logs, examples/vignettes/help, conformance/provenance/count/receipt guards through actual binding.
- Source archive identity and checksums; cran-comments draft; reviewer response process.
- Publication-status evidence separated into submitted/under review/accepted/indexed/binary-available; actual CRAN install/native compatibility verified before support claim.
- Explicit human action for any CRAN correspondence/submission/publication.

## Evidence produced by this prep run

- Disposable probe fixture: `tools/probes/r29-offline-vendor-qualification/`
- Historical Cargo-offline receipt (preserved): `tools/probes/r29-offline-vendor-qualification/receipt.json`
- Network-denied source-install receipt (preserved): `tools/probes/r29-offline-vendor-qualification/receipt-network-denial.json`
- Reproducible-archive receipt (new): `tools/probes/r29-offline-vendor-qualification/receipt-reproducibility.json`
- CI workflows (native Linux): `.github/workflows/r29-network-denial-qualification.yml`, `.github/workflows/r29-reproducibility-qualification.yml`
- Install/log artifacts: `tools/probes/r29-offline-vendor-qualification/out/`, `tools/probes/r29-offline-vendor-qualification/out-network-denial/`, `tools/probes/r29-offline-vendor-qualification/out-reproducibility/`

All claims in this document are bounded by those receipts and the cited source files. Missing/NOT_RUN/unsupported cells are not passes.

## Package-delivery findings and dispositions (2026-12-21, R #29 delivery slice)

Measured against `R CMD check --as-cran` on the clean candidate at main `3aeeb1c`
(full findings record: R #31 comment 7895790865):

- **Removed from the source archive:** top-level `references/` and `scripts/`
  (~46 KB unpacked). They are repository-CI control data executed by
  `declared-references.yml` from a checkout; no shipped R code or test reads
  them (every `.bh_find_repo_file()` lookup targets README/man/docs/tools).
  (`.Rbuildignore` lines are plain regexes — R compiles every line, so
  this rationale lives here rather than as comments in that file.)
  This clears the only real `--as-cran` WARNING (non-standard top-level files).
- **Kept by documented necessity — `src/rust/.cargo/config.toml`.** The hidden-
  directory NOTE is legitimate and accepted: Makevars unpacks `vendor.tar.xz`
  into `src/rust/vendor` and runs cargo with `--offline --locked` inside
  `src/rust`; source replacement resolves through this file. Excluding it would
  break the deterministic offline build the vendor lane exists to provide —
  removing the NOTE by removing the file would be exactly the kind of silenced
  diagnostic this list refuses. The vendor tree itself is deleted again by the
  build rule and never enters the checked or installed tree.
- **Kept by provenance — the >100-byte fixture paths.** The long-named members
  are the upstream-pinned canonical-counterpart fixtures whose FILE NAMES and
  digests are bound inside the shipped provenance manifests (retired-vector
  `replacementFile` records). Renaming them to please the portability NOTE would
  rewrite the historical identity of the fixtures the byte-checks attest to; the
  GNU-tar longname extension stores them byte-exactly. Residual, documented.
- **Kept by pin — the vendored engine's test corpus (~7 MB inside `src/`).**
  The vendored tree is a verbatim tag-identical copy of core-v0.4.0 whose files
  are digest-pinned by `src/rust/PROVENANCE-RUST.json` (92/92 verified on every
  acceptance run). Trimming it is a future vendoring-manifest decision for the
  core owners (R #28/#215), not a packaging tweak here. Measured composition of
  the 13.36 MB archive: vendor.tar.xz 10.80 MB (required offline input),
  engine corpus ≈7.0 MB unpacked inside `src/rust/engine/`, tests 1.81 MB
  (shipped acceptance), inst 0.42 MB, everything else under 0.6 MB.
- **Found, not silently patched — AppleDouble members inside `vendor.tar.xz`.**
  The archive (428 crate dirs, 25,658 entries) carries macOS `._*` AppleDouble
  companions created by the packaging host's tar at vendor-time. They are inert
  for cargo's offline build (verified by every green acceptance run) but are
  unnecessary packaged material. `vendor.tar.xz` is byte-pinned in
  PROVENANCE-RUST.json (`vendor_archive_sha256 7b864803…`), so cleaning it
  (COPYFILE_DISABLE=1 / `--no-mac-metadata`, regenerate, rotate the pin with its
  `previous` history) is a vendoring-manifest change owned by the core lane
  (R #28 vendoring / Tools #215) at the next deliberate core move — done alone
  it would break the 92/92 vendor verification this file exists to guarantee.

- **checkbashisms** is an environment tool-gap, not a package finding; a durable
  Linux readiness job (`.github/workflows/cran-readiness.yml`) installs it and
  runs `R CMD check --as-cran` so future claims rest on package evidence only.
