# R Documentation Plan: FAIRbioHeadersTools (Tools-R #30)

**Status:** planning artifact for [FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#30](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/30).
**Agent:** Veronica (Iceman Contributor Free, opencode-go) | **Family:** Iceman
**Date:** 2026-12-01 (completion pass; reconciles original 7 criteria and reopen audit #issuecomment-7322543456 / #issuecomment-7327683165)

This document is **planning only**. It does not add runtime/binding implementation, CRAN submission, package publication, registry/deployment action, or executed installed-package evidence. Proposed examples are labeled PROPOSED and are not executed evidence. Current/native behavior and future Rust-backed behavior are explicitly separated.

## Evidence / label legend

| Label | Meaning |
|---|---|
| **CURRENT (observed)** | Observed in current repository sources/CI/docs on the cited revision; not a claim of unreleased future behavior. |
| **PROPOSED** | Planned future documentation/test/example/packaging behavior; not executed. |
| **NOT_RUN** | Identified but not executed. Not a pass/fail. |
| **BLOCKED** | Cannot be completed until a named dependency/gate is satisfied. |

## 1. Current state, architecture transition, and authoritative sources

### 1.1 Current observed state (CURRENT)

- Package: `FAIRbioHeadersTools`, version `0.1.0` (`DESCRIPTION`).
- License field: `MPL-2.0 | file LICENSE` (`DESCRIPTION`) — preserve pipe form.
- Current implementation: native R + vendored C digest/gzip core in `src/` (`src/entry.c`, `src/gz.c`, `src/scan.c`, `src/sha512.c`); `DESCRIPTION` declares `NeedsCompilation: yes`, `SystemRequirements: C99 ...; zlib`, and a C compiler for source builds.
- Current R dependencies: `digest`, `jsonlite`, `jsonvalidate (>= 1.5.0)`, `yaml (>= 2.3.7)`; Suggests `testthat (>= 3.0.0)`, `withr` (`DESCRIPTION`).
- Public API exports: 33 `bh_*` function exports + 3 S3 methods (`print.bh_conformance`, `print.bh_read`, `print.bh_selection`) in `NAMESPACE`; `useDynLib(FAIRbioHeadersTools, .registration = TRUE, .fixes = "C_")`.
- Existing maintained docs/sources: `README.md`, `man/*.Rd` (roxygen-generated), `docs/CAPABILITY.md` (dated 2026-11-14 capability study, not a released-library claim), `docs/CAPABILITY-MATRIX.md`, `docs/NATIVE-ACCEPTANCE.md`, `docs/PLANNING_DOCS.md`, `docs/DIGEST.md`, CI workflows in `.github/workflows/`.

### 1.2 Future Rust-backed transition (PROPOSED, Project 14)

Post-cutover target: R remains a thin wrapper over the shared Rust core (extendr binding path) for FH parsing/selection/validation/checksum semantics. Until cutover is complete and verified, current native R+C build is the pre-cutover baseline. Documentation must not claim Rust-backed behavior as current. Any cutover will require dated, reviewed updates to build guards and capability claims (e.g., `build.yml` "Assert the acceptance path is native" currently rejects `Cargo.toml`).

### 1.3 Criterion 3 boundary (Rust ownership / support profiles / precision / unsupported layers)

| Area | Documentation rule |
|---|---|
| FH parsing/selection/validation/checksums | **CURRENT:** implemented in native R+C/jsonvalidate stack in this repo. **PROPOSED post-cutover:** Rust-owned semantics via shared core; R wrapper must not reimplement semantic rules. Plan must preserve this distinction in every user-facing doc. |
| Consumer support profiles | Docs must preserve consumer support profiles and explicit supported/unsupported/NOT_RUN layers; a metadata/schema pass does not imply checksum, parent-link, model, biology, or deposit certification. |
| Numeric precision boundary | Preserve current consumer exact-integer boundary of `2^53-1` for FHT completeness/count-like consumer checks: values above boundary raise `bh_limit` (S3 error class, not an export) rather than rounded validation. This is a **consumer boundary**, not a schema maximum. Carry forward through Rust cutover planning. |
| Unsupported serializations/model layers | Until separately accepted, docs must explicitly mark unsupported serializations/model layers as unsupported/NOT_RUN/proposed (e.g., JSON-LD/microdata/YAML standalone readers, write/combine/strip/convert, FHGM K3-K6/B1 where not implemented). No implied support. |

## 2. Documentation inventory, maintained source, regeneration, and coverage controls (Criterion 1)

| Documentation source | Type | Maintained by | Regeneration / check | CURRENT status |
|---|---|---|---|---|
| `R/*.R` roxygen2 blocks | Source of truth for function reference | Package maintainers / code authors changing exported API | `devtools::document()` / `roxygen2::roxygenise()`; verify generated `man/*.Rd` and `NAMESPACE` are in sync; CI/check via `R CMD check` | CURRENT |
| `man/*.Rd` | Generated reference pages | Generated from roxygen2; do not hand-edit as primary source | Regenerate from roxygen2; diff reviewed in PR | CURRENT |
| `NAMESPACE` | Generated export/S3 registration surface | Generated from roxygen2; reviewed for API changes | Regenerate; check for unintended export drift | CURRENT |
| `README.md` | User entry point | Package maintainers | Manual edit + review; link/lint checks as applicable | CURRENT |
| `docs/CAPABILITY.md` | Dated capability study (historical evidence) | Maintainers; do not rewrite as current release claim | Immutable study record except explicit provenance correction; cite with date/scope | CURRENT (study, 2026-11-14) |
| `docs/CAPABILITY-MATRIX.md` | Capability matrix | Maintainers / generator workflow if present | Update when capability changes; cite evidence; do not invent support | CURRENT |
| `docs/NATIVE-ACCEPTANCE.md` | Native acceptance policy | Maintainers | Update with reviewed policy changes only | CURRENT |
| `docs/PLANNING_DOCS.md` | Planning/design acceptance for #30 | Maintainers / #30 assignees | Updated by reviewed PRs; reconciled to issue criteria | CURRENT (this doc) |
| Vignettes (`vignettes/`, future) | User guides | Package maintainers | PROPOSED: build with `R CMD build/check`; no executed vignette claim until run in installed package context | PROPOSED |

### 1.1 Exported-function coverage and alias controls

| Control | Requirement | CURRENT evidence / source | Planned enforcement |
|---|---|---|---|
| Export inventory | Every `NAMESPACE` export/S3 method has a documented source and reference target. | `NAMESPACE` lists 33 function exports + 3 S3 methods; `man/` has Rd pages (e.g., `bh_read.Rd`). | PROPOSED: add CI/script check mapping NAMESPACE exports to Rd topics and roxygen sources; fail on missing. |
| Duplicate definition guard | No duplicate R function definitions silently shadowed by load order. | CURRENT: `tools/check_duplicate_defs.R` run in `build.yml`. | Keep mandatory in native acceptance. |
| Duplicate/missing alias controls | Rd aliases/topics must be unique where required; no missing alias for exported symbol; no stale alias. | PROPOSED documentation-control requirement (not claimed currently enforced by a dedicated alias script unless added). | PROPOSED: add `R CMD check`/pkgdown/index checks and/or a small R script to detect missing/duplicate aliases; fail closed in CI. |
| Example coverage | Every exported function has executable `\examples{}` or explicitly justified `\dontrun`/`\donttest` policy (prefer executable deterministic examples). | PROPOSED target; current coverage to be inventoried before claiming. | PROPOSED: inventory table in docs/test plan; R CMD check executes examples. |

## 3. Criterion 2 support matrix, prerequisites, behavior, and boundaries

### 3.1 Current vs proposed R/OS/CPU/core/ABI/contracts matrix (concrete)

Sources cited: `DESCRIPTION` (SystemRequirements/NeedsCompilation/deps), `.github/workflows/build.yml` (current CI matrix ubuntu-latest/macos-latest; R release), `docs/CAPABILITY-MATRIX.md` (capability/support claims), `docs/CAPABILITY.md` (dated 2026-11-14 single-host study, not released capability), `docs/NATIVE-ACCEPTANCE.md`.

| Dimension | CURRENT (observed) | PROPOSED / TARGET (not claimed supported) | Evidence required before claiming supported |
|---|---|---|---|
| R version | CI uses `r-version: 'release'` on GitHub runners (`build.yml`). Package metadata does not claim an older minimum beyond dependency constraints; no exhaustive R-version matrix observed. | Define minimum supported R version and tested matrix (e.g., release + oldrel) before release claim. | Executed CI matrix receipts on declared R versions; R CMD check logs. |
| OS | CURRENT CI: `ubuntu-latest`, `macos-latest`. Windows not in CI matrix; `src/Makevars.win` exists but CAPABILITY-MATRIX notes Windows compilation not verified. | Windows support may be proposed only after executed build/test/check evidence. No Windows support claim now. | Windows CI job or documented local run receipts with R CMD check/testthat/conformance evidence. |
| CPU/arch | Not explicitly claimed in DESCRIPTION. CAPABILITY.md study was macOS arm64 only (historical study). CI runners are GitHub-hosted defaults (arch not pinned as support contract here). | Any arch support claim (x86_64, arm64, etc.) must be tied to executed evidence. | CI/job receipts naming runner arch/OS/R version. |
| Core/binding implementation | Native R + vendored C core (`src/*.c`) with zlib; `jsonvalidate`/V8 for schema validation. | Post-cutover: R thin wrapper over shared Rust core via extendr; Rust owns FH parsing/selection/validation/checksum semantics. | Cutover PR with binding design, ABI checks, R CMD check/tests, installed-package acceptance, and dated build-guard update. |
| ABI/contracts | CURRENT: package validates released FHR/FHP/FHGFF3 contracts as bundled/pinned by repo; draft lane is opt-in and pinned by commit/SHA-256 (CAPABILITY-MATRIX). No Rust ABI yet. | Post-cutover: document Rust core ABI/version contract, extendr/Rust toolchain requirements, and compatibility policy. | Versioned ABI contract doc, CI checks, upgrade/rollback tests. |
| Schema/contract support | CURRENT capability matrix documents native/draft-lane/not-supported/not-applicable by operation/serialization/version (FHR/FHP/FHGFF3 released; FHT/FHGM draft lanes with stated limits). | Expand only with separately accepted implementation and evidence. | Updated CAPABILITY-MATRIX with executed tests/vectors and review. |
| Checksum implementation | CURRENT: vendored SHA-512/256 C core and strict gzip reader in `src/`. | PROPOSED post-cutover: Rust-owned checksum semantics; R wrapper must not silently change checksum behavior. | Conformance vectors, differential evidence labeled supplemental, installed-package tests. |

### 3.2 Installation/build prerequisites (CURRENT observed + documentation requirements)

| Topic | CURRENT observed | Documentation requirement (PROPOSED plan) |
|---|---|---|
| R/toolchain | R release in CI; package build from source requires C compiler; zlib; C99. | README/reference must list R, C compiler, zlib, and OS package hints; distinguish source install vs binary package when available. No unverified platform claim. |
| R package deps | Imports digest/jsonlite/jsonvalidate/yaml; Suggests testthat/withr. jsonvalidate uses V8 engine. | Document dependency purpose and failure modes (missing V8/jsonvalidate, schema engine issues). |
| Build/install commands | `R CMD build .` / `R CMD INSTALL ...` in CI. | Provide proposed install examples labeled PROPOSED until executed on released artifact; include local source build from checkout outside/repo as documented dev flow. |
| Native acceptance guards | `build.yml` asserts no foreign runtime subprocesses in R/src/inst and no foreign project files; runs vendor/draft-pin/duplicate-def checks. | Troubleshooting doc must explain these guards and how to diagnose failures. |

### 3.3 Upgrade/rollback documentation requirements

| Scenario | Required documentation | Status |
|---|---|---|
| Package upgrade | Document versioned contract/capability changes, NAMESPACE/Rd changes, migration notes, and any changed support-profile/precision behavior. | PROPOSED |
| Package rollback | Document how to reinstall prior released version/source tag (when releases exist), preserve old receipts/reports, and treat rollback as environment change requiring re-verification. | PROPOSED |
| Rust-cutover upgrade/rollback | Document pre-cutover/post-cutover compatibility, ABI/core version pin, fallback/rollback criteria, and explicit "not supported" states. No silent fallback. | PROPOSED, BLOCKED on cutover design |
| Schema/contract pin changes | Document digest-pinned contract updates, VENDORED/provenance updates, and required conformance reruns. | PROPOSED |

### 3.4 Public `bh_*` behavior documentation requirements (Criterion 2)

For every exported `bh_*` function and S3 method, reference docs must include: purpose; arguments (type/default/constraints); return shape/class; conditions/warnings/errors (classed conditions where used); side effects/resource cleanup; encoding/bytes/string/NA/NULL behavior; limits; unsupported cases; determinism/provenance expectations; and minimal executable example (or justified non-executable policy).

| Behavior area | Required documentation | CURRENT observed anchors |
|---|---|---|
| Byte/string/encoding | Treat inputs as raw bytes or UTF-8 text as applicable; document BOM/line-ending/checksum exact-byte rules; document path encoding assumptions. | CAPABILITY-MATRIX and format rules; `bh_extract_header`/read paths. |
| NA/NULL/empty | Document argument validation and error class/condition for NA/NULL/empty/length>1 where applicable. | PROPOSED doc requirement; tests should cover. |
| Resource cleanup | Document connection/file handle cleanup, temp file behavior, and no partial-output guarantees where relevant. | PROPOSED; especially for future write paths. |
| Limits | Document max header bytes/lines/nesting/YAML node limits as applicable, and 2^53-1 consumer boundary. | 2^53-1 boundary in current plan; other limits must cite source constants/tests. |
| Conditions/warnings | Document classed errors/warnings (e.g., `bh_limit`, `bh_input`, validation errors) and when raised. | `bh_limit` mentioned; full condition inventory PROPOSED. |
| Result shapes | Document returned lists/data frames/S3 classes/fields and stability policy. | PROPOSED per-function reference audit. |

## 4. Proposed examples and evidence labeling (Criterion 4)

All examples below are **PROPOSED** unless a future receipt records execution against an installed `FAIRbioHeadersTools` package outside checkout with environment/version details. No fabricated checksum, no implied scientific/deposit certification.

| Example ID | Case | Proposed installed R surface | Expected outcome | Fixture/provenance | Status |
|---|---|---|---|---|---|
| R-EX-VALID | Valid released-contract record read/verify/validate | `bh_read()`, `bh_verify()`, `bh_validate()` on pinned fixture | Valid read; verify/validate success as documented | Pinned deterministic fixture from vendored/shared conformance inputs with recorded digest | PROPOSED |
| R-EX-TAMPER | Tampered checksum/content | `bh_verify()` or `bh_validate()` on mutated copy | Detect mismatch/tamper; no pass | Copy fixture, mutate one byte, record mutation and expected failure | PROPOSED |
| R-EX-UNSUPPORTED | Unsupported serialization/model layer | `bh_read()`/`bh_validate_fhgm()`/draft-lane call per case | Explicit unsupported/NOT_RUN/blocked condition; no silent success | Pinned fixture/vector with documented unsupported reason | PROPOSED |
| R-EX-ERROR | Structured error (malformed input/invalid args) | Public `bh_*` argument/input validation path | Classed error/condition with actionable message; no crash/segfault | Deterministic malformed fixture or bad argument case | PROPOSED |
| R-EX-LIMIT | 2^53-1 consumer boundary | Consumer path exercising FHT completeness/count > 2^53-1 (future/appropriate fixture) | `bh_limit` raised; no rounded acceptance | Deterministic boundary fixture; provenance recorded | PROPOSED/BLOCKED until fixture/case is finalized |

## 5. R-native acceptance, guards, and failure rules (Criterion 5)

Primary acceptance is R-native through the actual installed package and real binding. Foreign/Rust-only drivers cannot determine primary R acceptance. Supplemental cross-language differentials are separately named, non-primary, and must not mask missing native coverage.

### 5.1 Primary acceptance commands/surfaces (PROPOSED execution plan)

- `R CMD build` / `R CMD check` on candidate source tarball (zero errors/warnings/notes target; any waiver explicitly recorded).
- `testthat` suite (including conformance and example checks) run in native R.
- Installed-package smoke/examples/vignettes run outside checkout against exact candidate artifact.
- Native acceptance guards in `tools/` and workflows remain green.

### 5.2 Required-suite/assertion accounting and fail-closed rules (explicit)

| Control | Fail-closed rule | Status |
|---|---|---|
| Missing required suite | If a required suite (unit, conformance, draft-lane, docs/examples smoke, or declared required workflow job) is missing from the receipt/CI evidence, **FAIL**. | PROPOSED (required) |
| Zero executed required cases | If any required suite reports zero executed cases/assertions/vectors, **FAIL** (not pass, not skip-pass). | PROPOSED (required) |
| Skipped required case/suite | Any skipped required test/example/vector/suite is **FAIL** unless explicitly marked optional by documented policy with rationale and maintainer-reviewed disposition; optional skips remain visible in receipt. | PROPOSED (required) |
| Missing-test/omission guard | Expected vector/case counts must be declared; observed < expected is **FAIL**. Observed > expected requires reviewed update. Count equality alone is insufficient without missing/zero/skip rules above. | PROPOSED (required); extends current count-guard intent |
| Fixture/provenance guard | Fixtures/vectors must be verified by digest/provenance before use; missing or mismatched provenance is **FAIL**. | CURRENT pattern in tooling; PROPOSED as explicit documented gate for all required suites |
| Receipt guard | Receipts must record package version, commit, R version, OS/arch, dependency versions, commands, suite counts, pass/fail/skip/NOT_RUN, and artifact digests. Missing receipt fields for required runs are **FAIL**. | PROPOSED |
| No primary delegation | Rust-only/foreign-driver pass cannot satisfy primary R acceptance. If native R suite not run, status is NOT_RUN/FAIL, never pass. | PROPOSED (required) |

### 5.3 CURRENT guard evidence (observed)

- `build.yml` runs native build/check/test flow on ubuntu-latest/macos-latest, asserts native acceptance path, runs duplicate-def check, vendor-previous self-test, draft-pin freshness self-test, installs package, runs `tools/run_tests.R` with `BH_MIN_TESTS=1000` and `tests.properties` requiring `failed=0`, `errors=0`, `skipped=0`, then runs R CMD check.
- `tools/check_duplicate_defs.R`, `tools/check_vendoring.R`, `tools/draft_pin_freshness.R`, `tools/selftest_vendor_previous.R` exist as native guards.

## 6. Criterion 6: reference/vignette/link/check troubleshooting and candidate-artifact docs

| Area | Proposed checks / evidence | Status |
|---|---|---|
| Rd/reference correctness | All exports have Rd; roxygen params/return/error docs match current signatures/behavior; no missing/duplicate aliases/topics. | PROPOSED |
| Vignette correctness | Vignettes build in R CMD check; use installed package; deterministic fixtures; label proposed/unexecuted content. | PROPOSED |
| Link/reference correctness | Internal Rd links, README/docs links, external spec links checked; broken links fail or are dispositioned with recorded rationale. | PROPOSED |
| R CMD check warnings/notes dispositions | Zero errors/warnings/notes target. Any remaining NOTE/WARNING requires documented disposition, owner, and resolution plan; no silent acceptance. | PROPOSED |
| Install/packaging troubleshooting | Document common failures: missing C compiler/zlib/V8/jsonvalidate, R version mismatch, source build on Windows/macOS/Linux, vendor/provenance check failures, draft-lane pin freshness failures. | PROPOSED |
| Candidate artifact docs | Exact source tarball/binary candidate must include README, LICENSE, man/Rd, vignettes (if built), docs required for users, and provenance metadata. Record what is shipped and checksums. | PROPOSED |

## 7. Criterion 7: ownership, versioning, candidate handoff, and CRAN-planning evidence boundary

| Item | Plan | Status |
|---|---|---|
| Maintained source ownership | R code owners maintain roxygen/Rd; docs maintainers maintain `docs/PLANNING_DOCS.md`, capability docs, and release notes; CI/workflow owners maintain native acceptance guards. Changes to exported API require same-PR doc update. | PROPOSED process; CURRENT owners implied by repo maintainers |
| Documentation versioning | Docs are versioned in git with package source; released docs tied to release tag/version. Planning docs labeled with date/revision context; capability study docs retain date/scope and are not rewritten as release claims. | PROPOSED |
| Regeneration policy | Regenerate man/NAMESPACE via roxygen2 before merge when R API docs change; regenerate capability artifacts by their documented generators only; do not hand-edit generated outputs as source of truth. | PROPOSED/CURRENT mixed (roxygen current practice) |
| Candidate-artifact handoff | Record for #31 the future submission-readiness evidence requirements: candidate source tarball, R CMD check log, test receipt, conformance receipt, doc build/link check evidence, installed-package smoke evidence, and known warnings/notes dispositions. Producing these artifacts is not a prerequisite for completing #30 or progressing #31's documentary planning. No submission/publication action. | PROPOSED |
| CRAN-publication issue handoff (#31) | #30 supplies planning/evidence requirements only. #31 handles CRAN-specific submission/publication planning/execution gates separately. | PROPOSED boundary |

## 8. Seven-criterion verification matrix (final planning reconciliation)

| #30 criterion | Plan coverage | Status in this plan |
|---|---|---|
| 1. Inventory existing roxygen/Rd help, README, capability guidance and examples; define maintained source and regeneration process, exported-function coverage and duplicate/missing alias controls. | §2, §2.1 | **Satisfied by plan** (factual inventory + controls; alias-control enforcement marked PROPOSED where not yet implemented). |
| 2. Cover installation/build prerequisites, supported R/OS/CPU/core/ABI/contracts, public bh_* arguments/result shapes, conditions/warnings, limits, byte/string/encoding/NA/null behavior, resource cleanup and upgrade/rollback. | §3.1-3.4 | **Satisfied by plan** with explicit current-vs-proposed matrix, cited capability sources, and no invented platform support. |
| 3. Document that FH parsing/selection/validation/checksums remain Rust-owned and preserve consumer support profiles, current numeric precision boundary and explicit unsupported serializations/model layers until separately accepted. | §1.2, §1.3 | **Satisfied by plan**; preserves 2^53-1 consumer boundary (`bh_limit`, not schema max) and current-vs-future Rust distinction. |
| 4. Plan valid/tampered/unsupported and structured-error examples through the installed R package and real binding, with local deterministic fixtures and no fabricated checksum or implied scientific/deposit certification. | §4 | **Satisfied by plan** (all PROPOSED, no executed claims). |
| 5. Use R-native primary documentation/example/vignette and R CMD check acceptance, including fixture/provenance and assertion/count/receipt/missing-test guards. Foreign/Rust-only drivers cannot determine primary R acceptance; supplemental cross-language jobs stay separate. | §5, §5.1-5.3 | **Satisfied by plan**; includes explicit fail-closed missing/zero/skipped-required-suite/assertion rules. |
| 6. Define future Rd/vignette/link/reference correctness, check warnings/notes dispositions, install/packaging troubleshooting and documentation shipped in the exact source/binary candidate; proposed examples are not executed evidence. | §6, §3.2-3.4, §4 | **Satisfied by plan**. |
| 7. Record docs ownership/versioning and the required documentation evidence for the separate CRAN-publication issue without creating documentation files or submitting packages now. | §7, §6 | **Satisfied by plan**. |

## 9. Boundaries / non-claims

- No binding implementation, CRAN submission, or package publication performed.
- No supported platform/OS/arch/R-version claim added beyond observed/cited evidence.
- No owner consent or executed example claimed.
- No release/publication/adoption/Q3b/frozen-artifact work.
