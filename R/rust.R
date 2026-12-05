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
