# R Documentation Plan: FAIRbioHeadersTools

This document outlines the plan for user and reference documentation for the Rust-backed `FAIRbioHeadersTools` R package.

## 1. Inventory of Existing Documentation
- **README.md**: High-level overview.
- **man/FAIRbioHeadersTools-package.Rd**: Basic package description.
- **docs/CAPABILITY.md**: Technical capabilities and support matrix.
- **Gap**: No function-level help pages, no vignettes, no executable examples in documentation.

## 2. Documentation Scope and Coverage

### 2.1 Reference Documentation (Rd/roxygen2)
All exported functions will have comprehensive roxygen2 blocks.
- **Function Coverage**:
    - `bh_read()`: Parsing FHR headers.
    - `bh_verify()`: Integrity and contract validation.
    - `bh_select()`: Record selection and filtering.
    - `bh_checksum()`: SHA-512/256 checksums.
    - `bh_contracts()`: Listing supported schema versions.
- **Detailed Content**:
    - **Arguments**: Type, default, and purpose.
    - **Return Values**: Result shapes (e.g., lists, data frames for records).
    - **Errors/Warnings**: Mapping of Rust `Result::Err` to R conditions/errors.
    - **Limits**: Maximum file sizes or nesting depths supported by the Rust core.

### 2.2 User Guides (Vignettes)
- **Getting Started**: Installation from GitHub, basic usage flow (Read $\to$ Verify $\to$ Use).
- **Advanced Usage**: Handling different FHR types (FHR, FHP, FHGFF3), custom selection queries.
- **Troubleshooting**: Common errors (e.g., "invalid checksum", "schema mismatch") and how to resolve them.

### 2.3 Examples
- **Executable Examples**: Every exported function will have a `\examples{}` section.
- **Scenario-based Examples**:
    - **Valid**: Standard compliant headers.
    - **Tampered**: Detecting a single-byte mutation.
    - **Unsupported**: Attempting to read an unsupported serialization.
- **Fixture Provenance**: All examples will use pinned, deterministic fixtures from the `FAIR-bioHeaders-Specification` repository.

## 3. Technical Constraints and Rust Integration
- **Ownership**: All parsing, selection, validation, and checksum logic is implemented in Rust. R serves as a thin wrapper via `extendr`.
- **Support Profile**: The R package inherits the support profile of the Rust core (e.g., UTF-8 strictness, SHA-512/256).
- **Encoding**: Inputs are treated as raw bytes or UTF-8 strings; numeric precision follows Rust's `f64` / `u64`.

## 4. CI and Acceptance Plan

### 4.1 Native R Acceptance
- **R CMD check**: Zero errors, warnings, or notes.
- **testthat**: Suite covering all documented examples and edge cases.
- **Documented Examples**: All `\examples{}` must run without error in CI.

### 4.2 Verification Guards
- **Receipt Guards**: Test outputs will be compared against pinned reference receipts.
- **Conformance Vectors**: The package will be validated against the 291 shared conformance vectors.

## 5. CRAN Publication Requirements
This plan provides the prerequisite evidence for the separate CRAN submission issue (#31):
- [ ] All exported functions documented.
- [ ] Vignettes covering primary use cases.
- [ ] `DESCRIPTION` field `License: MPL-2.0 | file LICENSE`.
- [ ] No dependence on non-CRAN system libraries beyond the Rust toolchain for installation.
