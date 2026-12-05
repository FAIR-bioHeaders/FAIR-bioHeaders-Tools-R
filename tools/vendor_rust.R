#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
#
# Regenerate the vendored Rust lane under src/rust (Tools-R #28).
#
# Run manually from the repository root whenever the engine pin (a FAIR-bioHeaders-
# Tools `core-v*` tag) or an extendr/crate version changes. This script is a
# RECORDING of the exact, ordered steps — it performs the git archive,
# workspace narrowing and hashing that are safe to automate, but the cargo
# vendor step must run where the pinned Rust toolchain is available, and the
# resulting digests MUST be reviewed in the diff before commit. Nothing here
# publishes anything.
#
#   Rscript tools/vendor_rust.R <tools-checkout> <tag>     # plan + hashes
#
# Steps (1-3 run in the TOOLS clone, 4-6 here):
#   1. git -C <tools> archive <tag> Cargo.toml Cargo.lock \
#        rust-toolchain.toml LICENSE \
#        crates/fair-bioheaders-tools crates/fair-bioheaders-tools-bundles \
#        | tar x -C src/rust/engine
#   2. Narrow src/rust/engine/Cargo.toml workspace members/default-members to
#      ONLY the two crates above (recorded in PROVENANCE-RUST.json; every other
#      byte of the engine tree stays tag-identical, per-file SHA-256 recorded).
#   3. Extend src/rust/Cargo.toml with extendr-api = "=0.9.0" + the path dep
#      (exact versions come from cargo resolve, frozen in src/rust/Cargo.lock).
#   4. cd src/rust && cargo generate-lockfile && cargo vendor --locked \
#        > config/cargo.config   (config/ is committed)
#   5. tar cJf vendor.tar.xz vendor   (vendor/ itself stays .gitignored)
#   6. Rscript tools/vendor_rust.R --record   (rewrites PROVENANCE-RUST.json)
# The package build (src/Makevars) then compiles ONLY offline (--locked
# --offline from vendor.tar.xz + engine/); CI verifies that path.

args <- commandArgs(trailingOnly = TRUE)
root <- "src/rust"

sha256_file <- function(f) unname(digest::digest(f, algo = "sha256", file = TRUE))

if (identical(args[[1L]], "--record")) {
  files <- c(
    "crates/fair-bioheaders-tools/src/checksum.rs",
    "crates/fair-bioheaders-tools/src/lib.rs",
    "crates/fair-bioheaders-tools/Cargo.toml",
    "crates/fair-bioheaders-tools-bundles/data/bundle.json"
  )
  prov <- jsonlite::fromJSON(file.path(root, "PROVENANCE-RUST.json"))
  prov$registry$vendor_archive_sha256 <- sha256_file(file.path(root, "vendor.tar.xz"))
  prov$registry$cargo_lock_sha256 <- sha256_file(file.path(root, "Cargo.lock"))
  prov$engine$files <- data.frame(
    file = files,
    sha256 = vapply(files, function(f) sha256_file(file.path(root, "engine", f)), ""),
    source = paste0("git archive <tag> -- ", files),
    stringsAsFactors = FALSE
  )
  prov$toolchain$verified_rustc <- system("rustc -V", intern = TRUE)
  writeLines(jsonlite::toJSON(prov, auto_unbox = TRUE, pretty = 2),
             file.path(root, "PROVENANCE-RUST.json"))
  cat("recorded", nrow(prov$engine$files), "engine file digests + archive/lock hashes\n")
  quit(status = 0)
}

if (length(args) < 2L) stop("usage: vendor_rust.R <tools-checkout> <core-tag> | --record")
tools <- args[[1L]]; tag <- args[[2L]]
cat("PLAN for pinning", tag, "from", normalizePath(tools), "\n")
cat("  see header steps 1-6; verify each recorded sha256 against\n")
cat("  `git -C <tools> show ", tag, ":<path> | sha256sum`\n", sep = "")
