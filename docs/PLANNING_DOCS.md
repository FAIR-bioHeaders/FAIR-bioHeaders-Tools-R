# R Documentation Plan: FAIRbioHeadersTools

**Status:** planning artifact for [FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#30](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/30).
**Scope:** planning only. No code, documentation source, workflows, package metadata, artifacts, submissions, or releases are changed by this plan.

This plan distinguishes the verified current package state (§1, §3) from a conditional target-state documentation plan (§2, §4, §7). The current package has no Rust/extendr backend. If the planned Rust-backed architecture lands, the target-state docs must describe Rust ownership of FH semantics, core and ABI identity, installation requirements, and acceptance through the installed R binding. These are planning requirements, not claims that the backend, binding, or acceptance evidence currently exist; update the plan and resulting docs only when the architecture lands and is evidenced.

## 1. Inventory of Existing Documentation

Current surfaces (verify against `main` before implementation):
- `README.md` - package overview and current native implementation description.
- `man/FAIRbioHeadersTools-package.Rd` - package-level Rd.
- `docs/CAPABILITY.md` - capability/support matrix.
- `docs/CONFORMANCE.md` / conformance receipts where present.
- `DESCRIPTION`, `NAMESPACE`, `R/`, `src/`, `tests/` - source of truth for exported API, dependencies, and implementation boundaries.

Gaps to plan for: complete exported-function Rd coverage, vignettes, executable installed-package examples, installation/build/troubleshooting docs, and explicit support/limit/encoding/precision documentation.

## 2. Documentation Scope and Coverage

### 2.1 Reference Documentation (Rd/roxygen2)

All exported functions must have comprehensive roxygen2 blocks, regenerated Rd, and alias/duplicate controls. The current `NAMESPACE` is empty, so there are no existing function exports to inventory. The names below are provisional documentation candidates, not an implemented API; reconcile them against a versioned wrapper artifact before implementation and track coverage against that artifact's exports.

| Area | Provisional API candidates (not current exports) | Documentation requirements |
| --- | --- | --- |
| Read/inspect | `bh_read`, `bh_extract_header`, `bh_types` | Arguments, return shapes, encoding/bytes behavior, supported file forms, errors/warnings. |
| Select/validate/verify | `bh_select`, `bh_validate`, `bh_verify`, `bh_verify_links`, `bh_checksum` | Selection semantics, validation/verification result shapes, checksum behavior, condition/warning mapping, limits. |
| Checksums/digests/streams | `bh_digest_bytes`, `bh_digest_stream`, `bh_sha512`, `bh_sha512_256`, `bh_sha512_256_available`, `bh_sha512_256_b64`, `bh_sha512_256_file`, `bh_stream_scan`, `bh_stream_update`, `bh_stream_value` | Byte/string input rules, streaming lifecycle, availability/unsupported cases, determinism, memory/resource cleanup. |
| Contracts/capabilities/releases | `bh_contracts`, `bh_capability`, `bh_releases`, `bh_rule_coverage` | Supported contract/profile identifiers, capability reporting, version/release semantics, explicit unsupported forms. |
| Draft lane (opt-in) | `bh_draft_default_off`, `bh_draft_fhgm_vectors`, `bh_draft_lane`, `bh_draft_pins`, `bh_draft_vectors` | Default-off behavior, pin/provenance requirements, no claim of released support. |
| FHGM/model checks | `bh_fhgm_models`, `bh_validate_fhgm` | Model-layer scope, separation from header schema/integrity checks, unsupported/NOT_RUN handling. |
| Conformance/diagnostics | `bh_conformance`, `bh_conformance_report`, `bh_dialect_probe`, `bh_parent_links` | Fixture provenance, report shape, diagnostic interpretation, non-certification language. |

For every exported function document: arguments (type/default/purpose), return value/shape, errors/conditions/warnings, limits, bytes/string/encoding/NA/null behavior, side effects/resource cleanup, and examples with deterministic fixtures.

### 2.2 User Guides (Vignettes)

- **Getting Started**: installation/build prerequisites, source build, basic flow (read -> verify/validate -> inspect), and supported R/OS/CPU assumptions as evidenced.
- **Capabilities and limits**: supported FH types/serializations/contracts, draft-lane opt-in behavior, explicit unsupported forms/model layers.
- **Troubleshooting**: schema/validation failures, checksum mismatches, encoding issues, missing system requirements, and upgrade/rollback notes.

### 2.3 Examples

- Executable examples for exported functions, runnable in `R CMD check` / installed-package contexts as applicable.
- Scenario coverage: valid, tampered, unsupported/NOT_RUN, and structured-error cases.
- Fixtures must be local, deterministic, and provenance-recorded; no fabricated checksums or implied scientific/deposit certification.

## 3. Technical Constraints and Current Implementation

- **Current architecture:** the repository contains a minimal R package foundation with package-level roxygen/Rd help, an empty `NAMESPACE`, and no `src/` implementation. `DESCRIPTION` declares no `Imports`, `Suggests`, or `SystemRequirements`. `docs/CAPABILITY.md` records a standalone capability study, not implemented package functionality; its dependency and backend observations must not be presented as current package requirements or support.
- **Not present:** no `extendr`/Rust toolchain dependency is declared in the current package; do not document Rust/extendr as the active implementation unless and until that change lands with evidence.
- **Conditional target state (not implemented or validated):** if the Rust-backed architecture lands, document Rust ownership of FH semantics, the identity/version relationship between the Rust core and R ABI, installation/build requirements, and acceptance through the actual installed R binding. These are target-state planning requirements only.
- **Precision/typing (R-specific, per accepted R #28 decisions):** R has no `u64`. Do not claim Rust `f64`/`u64` inheritance. The accepted R consumer boundary retains C1 `>2^53-1` as `LIMIT.consumer-integer`; docs must require exact-value preservation/classed precision warnings and a lossless mode for projections where applicable. Document integer/count/offset behavior as actually implemented and evidenced.
- **Support boundaries (R-specific, per accepted R #28 decisions):** retain unsupported JSON-LD/microdata/model layers even when an engine supports them, unless separately accepted with evidence. Describe FH parsing/selection/validation/checksum semantics according to the actual implementation and supported profiles; do not claim unsupported serializations/model layers. Keep draft-lane behavior opt-in and clearly labeled.

## 4. CI and Acceptance Plan

### 4.1 Native R Acceptance

- **Planned target-state acceptance (not implemented or validated):** after the backend and binding exist, primary acceptance is R-native and runs through the actual installed package and real binding: `R CMD check`, `testthat`, installed-package behavior, and documented examples as applicable.
- Do not treat Rust-only or foreign-driver tests as primary R acceptance. Supplemental cross-language/reference differential jobs, if any, are separately named, non-substituting, and not required for primary R acceptance.
- Validate against pinned shared conformance vectors/fixtures where applicable, with provenance and receipt guards.

### 4.2 Verification Guards (fail-closed)

- Fixture/provenance guards: R-native verification of input/fixture identity (digests/pins/provenance) before acceptance claims.
- Assertion/count/receipt guards: record expected and executed assertion/test counts; zero/missing/skipped required suites fail acceptance.
- Missing-test guards: absent required test files/suites/vectors are failures, not passes.
- Installed-binding identity: record the actual installed package/binding path/version used for acceptance.
- Check warnings/notes dispositions recorded explicitly.
- Proposed examples are not executed evidence until run in the required context.

## 5. CRAN / Publication Evidence (separate issue)

This plan provides prerequisite documentation evidence for [#31](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/31) but does not submit/publish. Before CRAN/publication claims: complete exported-function docs, vignettes, executable examples, check cleanly in the required environments, and record exact source/binary candidate evidence.

## 6. Ownership, Maintenance, and Handoff

- **Ownership/versioning:** assign documentation owner in #30 before implementation starts. Keep docs versioned with package source; define maintained roxygen source/regeneration process and duplicate/missing alias controls.
- **Packaging/shipping:** help/vignettes/reference docs must ship in the exact source/binary candidate being claimed; document build/regeneration steps.
- **Behavior documentation:** cover NA/null/empty behavior, resource cleanup, conditions/warnings, upgrade/rollback, and installation/troubleshooting.
- **Links:** prerequisite artifacts [#28](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/28), [#29](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/29); CRAN publication planning [#31](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/31).
- Any future Rust-core migration requires updating architecture/installation/support docs with evidence; do not pre-announce unavailable backends.

## 7. #30 Criterion-to-section checklist

| #30 acceptance criterion | Plan section | Planned evidence / artifact |
| --- | --- | --- |
| Inventory roxygen/Rd/README/capability/examples; maintained source/regeneration; exported-function coverage; duplicate/missing alias controls. | §1, §2.1, §6 | NAMESPACE/export inventory, roxygen regeneration process, alias-control checks. |
| Installation/build prerequisites; supported R/OS/CPU/core/ABI/contracts; public bh_* args/result shapes; conditions/warnings; limits; bytes/string/encoding/NA/null; resource cleanup; upgrade/rollback. | §2.1, §2.2, §3, §6 | Rd/vignette content, installed-package examples, troubleshooting/upgrade notes. |
| Conditional target state: Rust-owned FH semantics; preserve consumer support profiles, current numeric precision boundary, and explicit unsupported serializations/model layers until separately accepted. No target backend or acceptance is implemented or validated yet. | §3 | Architecture statement, R #28 precision/support boundary text, unsupported-case docs. |
| Valid/tampered/unsupported and structured-error examples through installed R package and real binding, with local deterministic fixtures and no fabricated checksum/implied certification. | §2.3, §4 | Installed-package executable examples, fixture provenance. |
| R-native primary documentation/example/vignette and R CMD check acceptance, including fixture/provenance and assertion/count/receipt/missing-test guards. Foreign/Rust-only drivers cannot determine primary R acceptance. | §4.1, §4.2 | R CMD check/testthat receipts, guard outputs, installed-binding identity. |
| Future Rd/vignette/link/reference correctness, check warnings/notes dispositions, install/packaging troubleshooting and documentation shipped in exact source/binary candidate; proposed examples not executed evidence. | §4.2, §5, §6 | Check logs, warning/note disposition, packaged-doc verification. |
| Record docs ownership/versioning and required documentation evidence for separate CRAN-publication issue without creating docs files or submitting packages now. | §5, §6 | Owner assignment, versioned doc artifacts, #31 evidence checklist. |
