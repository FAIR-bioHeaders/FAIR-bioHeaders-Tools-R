# R Documentation Plan: FAIRbioHeadersTools

This document outlines the plan for user and reference documentation for the `FAIRbioHeadersTools` R package.

## 1. Current State and Architecture Transition
The package is currently implemented as native R with vendored C extensions (`src/entry.c`, `gz.c`, `scan.c`, `sha512.c`) and depends on `jsonvalidate` (V8).

**Project 14 (Rust Migration) Transition**:
This plan describes the documentation requirements for the *future* Rust-backed version of the package, where R serves as a thin wrapper via `extendr` and all FH semantics are delegated to the Rust core. Until the cutover is complete and verified, the current build is considered "pre-cutover." Documentation for the current native build is maintained as a baseline.

## 2. Inventory of Existing Documentation
- **README.md**: High-level overview.
- **man/FAIRbioHeadersTools-package.Rd**: Basic package description.
- **docs/CAPABILITY.md**: Technical capabilities and support matrix.
- **Existing function help and examples**: R sources contain roxygen2 blocks that generate function-level Rd pages and executable examples in `man/` (for example, `R/read.R` and `man/bh_read.Rd`). Maintain roxygen blocks as the source, preserve existing topics and examples during migration, and audit coverage and duplicate/missing aliases to identify remaining gaps.

## 3. Documentation Scope and Coverage

### 3.1 Reference Documentation (Rd/roxygen2)
All exported functions will have comprehensive roxygen2 blocks.
- **Function Coverage**:
    - **Header Handling**: `bh_read`, `bh_extract_header`, `bh_stream_scan`, `bh_stream_value`, `bh_stream_update`.
    - **Verification**: `bh_verify`, `bh_validate`, `bh_validate_fhgm`, `bh_verify_links`.
    - **Selection**: `bh_select`.
    - **Checksums**: `bh_checksum`, `bh_sha512`, `bh_sha512_256`, `bh_sha512_256_available`, `bh_sha512_256_b64`, `bh_sha512_256_file`, `bh_digest_bytes`, `bh_digest_stream`.
    - **Metadata/Contracts**: `bh_contracts`, `bh_releases`, `bh_types`, `bh_capability`, `bh_rule_coverage`, `bh_dialect_probe`.
    - **Draft Lane**: `bh_draft_default_off`, `bh_draft_lane`, `bh_draft_pins`, `bh_draft_vectors`, `bh_draft_fhgm_vectors`.
    - **Other**: `bh_parent_links`, `bh_conformance`, `bh_conformance_report`, `bh_fhgm_models`.
- **Detailed Content**:
    - **Arguments**: Type, default, and purpose.
    - **Return Values**: Result shapes (e.g., lists, data frames for records).
    - **Errors/Warnings**: Mapping of Rust `Result::Err` (post-cutover) or C errors (pre-cutover) to R conditions/errors.
    - **Limits**: Maximum file sizes or nesting depths supported by the core.

### 3.2 User Guides (Vignettes)
- **Getting Started**: Installation from GitHub, basic usage flow (Read $\to$ Verify $\to$ Use).
- **Advanced Usage**: Handling different FHR types (FHR, FHP, FHGFF3), custom selection queries, and using the draft lane.
- **Troubleshooting**: Common errors (e.g., "invalid checksum", "schema mismatch") and how to resolve them.

### 3.3 Examples
- **Executable Examples**: Every exported function will have a `\examples{}` section.
- **Scenario-based Examples**:
    - **Valid**: Standard compliant headers.
    - **Tampered**: Detecting a single-byte mutation.
    - **Unsupported**: Attempting to read an unsupported serialization.
- **Fixture Provenance**: All examples will use pinned, deterministic fixtures from the `FAIR-bioHeaders-Specification` repository.

## 4. Technical Constraints and Rust Integration
- **Ownership**: Post-cutover, all parsing, selection, validation, and checksum logic is implemented in Rust.
- **Numeric Precision**: R's double-precision numeric representation imposes the current consumer exact-integer boundary of $2^{53}-1$. FHT completeness counts above this boundary raise `bh_limit` rather than being validated using rounded values. Preserve this consumer limit through the Rust cutover; it is not a schema maximum.
- **Encoding**: Inputs are treated as raw bytes or UTF-8 strings.

## 5. CI and Acceptance Plan

### 5.1 Native R Acceptance
- **R CMD check**: Zero errors, warnings, or notes.
- **testthat**: Suite covering all documented examples and edge cases.
- **Documented Examples**: All `\examples{}` must run without error in CI.

### 5.2 Verification Guards
- **Receipt Guards**: Test outputs will be compared against pinned reference receipts.
- **Fixture Accounting**: CI must verify that the exact number of expected vectors is processed, ensuring no silent omissions.
- **Provenance Guards**: Fixtures must be verified by hash before use to prevent undetected mutations.
- **Conformance**: The package will be validated against the 291 shared conformance vectors.

## 6. CRAN Publication Requirements
This plan provides the prerequisite evidence for the separate CRAN submission issue (#31):
- [ ] All exported functions documented.
- [ ] Vignettes covering primary use cases.
- [ ] `DESCRIPTION` field `License: MPL-2.0 | file LICENSE`.
- [ ] No dependence on non-CRAN system libraries beyond the Rust toolchain for installation.
