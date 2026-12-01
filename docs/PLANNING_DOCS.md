# R Documentation Plan: FAIRbioHeadersTools

**Status:** planning artifact for [FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#30](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/30).
**Scope:** planning only. No code, documentation source, workflows, package metadata, artifacts, submissions, or releases are changed by this plan.

This plan is grounded in the current `FAIRbioHeadersTools` package as present on `main` (native R + vendored C). It does **not** describe a Rust/extendr backend because that architecture is not present in the current package. Future Rust-core integration is tracked separately in the federation/Tools migration work; if/when that architecture lands with evidence, this plan and the resulting docs must be updated to describe the actual installed package.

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

All exported functions must have comprehensive roxygen2 blocks, regenerated Rd, and alias/duplicate controls. The inventory below is the current NAMESPACE export surface (33 exports); documentation coverage must be tracked against `NAMESPACE`/roxygen exports, not a hand-picked subset.

| Area | Current exports (NAMESPACE) | Documentation requirements |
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

- **Current architecture:** native R package with vendored C sources in `src/` (`entry.c`, `gz.c`, `scan.c`, `sha512.c` and headers) and R dependencies declared in `DESCRIPTION` (imports include `digest`, `jsonlite`, `jsonvalidate` (>= 1.5.0), `yaml`; suggests `testthat`, `withr`). `SystemRequirements` declare C99, zlib, and a C compiler for source builds. JSON Schema draft 2020-12 validation is performed through `jsonvalidate`/ajv/V8 as declared by the package; SHA-512/256 and strict gzip/scan behavior are provided by vendored C.
- **Not present:** no `extendr`/Rust toolchain dependency is declared in the current package; do not document Rust/extendr as the active implementation unless and until that change lands with evidence.
- **Precision/typing:** R has no `u64`. Document integer/count/offset behavior as it actually exists in the package; do not claim Rust `u64` types. Current accepted consumer limit for exact integer round-trips is 2^53-1 unless implementation and evidence change.
- **Support boundaries:** FH parsing/selection/validation/checksum semantics must be described according to the actual implementation and supported profiles; do not claim unsupported serializations/model layers. Keep draft-lane behavior opt-in and clearly labeled.

## 4. CI and Acceptance Plan

### 4.1 Native R Acceptance

- Primary acceptance is R-native: `R CMD check`, `testthat`, installed-package behavior, and documented examples as applicable.
- Do not treat Rust-only or foreign-driver tests as primary R acceptance. Supplemental cross-language checks, if any, are separately named and non-substituting.
- Validate against pinned shared conformance vectors/fixtures where applicable, with provenance and receipt guards.

### 4.2 Verification Guards

- Fixture/provenance and assertion/count/receipt/missing-test guards.
- Check warnings/notes dispositions recorded explicitly.
- Proposed examples are not executed evidence until run in the required context.

## 5. CRAN / Publication Evidence (separate issue)

This plan provides prerequisite documentation evidence for [#31](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R/issues/31) but does not submit/publish. Before CRAN/publication claims: complete exported-function docs, vignettes, executable examples, check cleanly in the required environments, and record exact source/binary candidate evidence.

## 6. Ownership and Handoff

- Owner for implementation PR(s): assign in #30 before implementation starts.
- Keep docs versioned with package source; avoid duplicating normative schema text from Specification.
- Any future Rust-core migration requires updating architecture/installation/support docs with evidence; do not pre-announce unavailable backends.
