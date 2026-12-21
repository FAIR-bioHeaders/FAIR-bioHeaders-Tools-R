# SPDX-License-Identifier: MPL-2.0
# Native R <-> Rust (extendr) binding for the shared FAIR-bioHeaders core
# (Tools-R #28). The library under src/rust is built offline from the vendored
# engine sources and crate archive; see rust/PROVENANCE-RUST.json.
#
# Thin adapter only: raw R bytes in, the shared engine's
# `fair_bioheaders_tools::checksum` out. All FH* semantics (FIPS 180-4 §5.3.8,
# docs/FORMAT.md rule R4, canonical padded base64) live in the Rust engine —
# nothing here parses, selects, validates or reimplements anything.
#
# No fallback exists: the routines below are provided ONLY by the compiled Rust
# static library. A build missing them fails at load rather than silently
# substituting another hash, which would yield a plausible 44-character value
# for every file (docs/DIGEST.md).

.bh_rust <- new.env(parent = emptyenv())


# extendr exports each #[extendr] function as the C entry point `wrap__<name>`
# in the package shared object; resolve them once at load.
.bh_rust_init <- function(pkgname) {
  # All Rust-lane calls go through the registered dispatcher bh_extendr
  # (src/entry.c): the registration table is the only lookup channel that
  # behaves identically on Windows (restricted DLL exports) and unix. The
  # dispatcher itself carries no logic.
  disp <- get0("C_bh_extendr", envir = asNamespace(pkgname), inherits = FALSE)
  if (is.null(disp)) {
    stop(
      "the extendr dispatcher routine C_bh_extendr is missing from this build; ",
      "reinstall from source with a Rust toolchain >= 1.85 (DESCRIPTION ",
      "SystemRequirements). Do not work around this by routing digests through ",
      "another implementation: a different or truncated hash yields a plausible ",
      "value that is wrong for every file (docs/FORMAT.md rule R4).",
      call. = FALSE
    )
  }
  assign("digest_b64", function(bytes) .Call(C_bh_extendr, 0L, bytes), envir = .bh_rust)
  assign("digest_raw", function(bytes) .Call(C_bh_extendr, 1L, bytes), envir = .bh_rust)
  assign("digest_hex", function(bytes) .Call(C_bh_extendr, 2L, bytes), envir = .bh_rust)
  assign("probe", function() .Call(C_bh_extendr, 3L, NULL), envir = .bh_rust)
  # Rule predicates (Tools-R #28 slice 2): docs/FORMAT.md R4 canonical base64
  # and R5 checksum-line shape, evaluated by the vendored engine's own
  # checksum.rs over exact UTF-8 bytes. Callers pass charToRaw(enc2utf8(x));
  # NA must be handled R-side (charToRaw(NA) errors).
  assign("canonical_b64", function(bytes) .Call(C_bh_extendr, 4L, bytes), envir = .bh_rust)
  assign("checksum_line_strict", function(bytes) .Call(C_bh_extendr, 5L, bytes), envir = .bh_rust)
  # G1 (FHGFF3 line 1) version-line predicate, same rules as above (slice 3).
  assign("gff_version_line", function(bytes) .Call(C_bh_extendr, 6L, bytes), envir = .bh_rust)
  # Release-tag FORM (vN.N.N): engine selection::is_release (slice 4).
  assign("is_release", function(bytes) .Call(C_bh_extendr, 7L, bytes), envir = .bh_rust)
  invisible(TRUE)
}

# Load-time identity/reachability check through the linked engine: a fixed
# probe containing an embedded NUL must digest to the value independently
# produced by two independent external implementations (the OpenSSL command-line
# digest tool and CPython's hashlib; recorded in R #28 evidence). A
# missing, mislinked or substituted library fails HERE, at load, not later
# inside a checksum.
.bh_rust_selftest <- function() {
  got <- .bh_rust$probe()
  expected <- "Nb20OjIsPjYdc/VybIo3Uv6BQ0KZsg23Q75LkRPoVaQ="
  if (!identical(got$backend, "rust/extendr/fair-bioheaders-tools") ||
      !identical(unname(got$probe_b64), expected) ||
      !identical(as.integer(got$digest_len), 32L)) {
    stop(
      "the extendr engine self-test failed at load (backend ", sQuote(as.character(got$backend)),
      ", probe ", sQuote(as.character(got$probe_b64)), ", expected ", sQuote(expected),
      "); this build would compute checksums that match no real FAIR-bioHeaders file. ",
      "See docs/DIGEST.md and rust/PROVENANCE-RUST.json.",
      call. = FALSE
    )
  }
  # Rule-predicate operations (slice 2) must be present AND agree with the
  # engine's checksum.rs on fixed vectors; a stale or mislinked library fails
  # here at load rather than silently redefining R4/R5 acceptance later.
  b0 <- paste0(strrep("A", 43), "=")
  pred_ok <- identical(.bh_rust$canonical_b64(charToRaw(b0)), TRUE) &&
    identical(.bh_rust$canonical_b64(charToRaw(paste0(strrep("A", 42), "B="))), FALSE) &&
    identical(.bh_rust$canonical_b64(charToRaw("")), FALSE) &&
    identical(.bh_rust$checksum_line_strict(charToRaw(paste0("checksum: ", b0))), TRUE) &&
    identical(.bh_rust$checksum_line_strict(charToRaw("checksum:B0")), FALSE) &&
    identical(.bh_rust$checksum_line_strict(charToRaw(paste0("checksum: '", strrep("A", 43), "=\""))), FALSE) &&
    identical(.bh_rust$gff_version_line(charToRaw("##gff-version 3")), TRUE) &&
    identical(.bh_rust$gff_version_line(charToRaw("##gff-version 3.2.6\t")), TRUE) &&
    identical(.bh_rust$gff_version_line(charToRaw("##gff-version 4")), FALSE) &&
    identical(.bh_rust$gff_version_line(charToRaw("##gff-version 3.2")), FALSE) &&
    identical(.bh_rust$is_release(charToRaw("v0.6.0")), TRUE) &&
    identical(.bh_rust$is_release(charToRaw("v10.0.110")), TRUE) &&
    identical(.bh_rust$is_release(charToRaw("v1.2")), FALSE) &&
    identical(.bh_rust$is_release(charToRaw("v1.2.3.4")), FALSE) &&
    identical(.bh_rust$is_release(charToRaw("V1.2.3")), FALSE) &&
    identical(.bh_rust$is_release(charToRaw("v1.2.3x")), FALSE)
  if (!isTRUE(pred_ok)) {
    stop(
      "the extendr rule-predicate self-test failed at load (ops 4/5/6/7: R4/R5/G1/release ",
      "form from docs/FORMAT.md and SCHEMA-VERSIONS.md); this build's linked engine does ",
      "not answer the checksum, version-line and release-form rules as vendored in ",
      "src/rust. Reinstall from source (Tools-R #28).",
      call. = FALSE
    )
  }
  invisible(TRUE)
}

# Which implementation backs the SHA-512/256 digest lane (internal diagnostic,
# not API): reports the linked backend of bh_sha512_256() — the shared
# FAIR-bioHeaders Rust core through the thin extendr adapter (Tools-R #28).
# Reachability/identity only; there is no switch and no fallback.
bh_digest_backend <- function() {
  got <- .bh_rust$probe()
  list(
    backend = got$backend,
    probe_b64 = unname(got$probe_b64),
    digest_len = as.integer(got$digest_len)
  )
}
