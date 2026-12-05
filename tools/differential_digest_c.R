#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
#
# SUPPLEMENTAL C-vs-Rust digest parity (Tools-R #28 review round 1, finding 4).
# The required suite is anchored ONLY to independent external constants
# (openssl/Python hashlib). Parity against the retained legacy C core is drift
# evidence, not primary acceptance, so it lives here and runs in the
# non-blocking "Supplemental digest parity" workflow - never inside
# R CMD check / tests/testthat, where a C-side defect would gate the Rust lane.
#
#   Rscript tools/differential_digest_c.R
#
# Requires the package (with BOTH lanes compiled) to be installed.
.libPaths(c(Sys.getenv("BH_DIFF_LIB"), .libPaths()))
suppressPackageStartupMessages(library(FAIRbioHeadersTools))

ns <- asNamespace("FAIRbioHeadersTools")
c_digest <- get("C_digest", envir = ns)
algo_num <- get(".bh_algo_number", envir = ns)

set.seed(28)
fails <- 0L
for (i in 1:200) {
  n <- sample(c(0L, 1L, 2L, 17L, 63L, 64L, 65L, 1000L, 9999L, 100003L), 1)
  b <- as.raw(sample(0:255L, n, replace = TRUE))
  rust <- bh_sha512_256(b, "hex")
  legacy <- .Call(c_digest, b, algo_num("sha512-256"), "hex")
  if (!identical(rust, legacy)) {
    cat(sprintf("MISMATCH len=%d rust=%s c=%s\n", n, rust, substr(legacy, 1, 16)))
    fails <- fails + 1L
  }
}
# fixed external anchors re-checked here as a cross-guard of both lanes
stopifnot(
  identical(bh_sha512_256(charToRaw("abc"), "hex"),
            "53048e2681941ef99b2e29b76b4c7dabe4c2d0c634fc6d46e0e2f13107e7af23"),
  identical(.Call(c_digest, charToRaw("abc"), algo_num("sha512-256"), "hex"),
            "53048e2681941ef99b2e29b76b4c7dabe4c2d0c634fc6d46e0e2f13107e7af23")
)
if (fails > 0L) {
  cat("SUPPLEMENTAL PARITY: ", fails, "mismatches (drift signal; non-blocking)\n")
  quit(status = 1)
}
cat("supplemental C/Rust digest parity: 200/200 agree, external anchors OK\n")
