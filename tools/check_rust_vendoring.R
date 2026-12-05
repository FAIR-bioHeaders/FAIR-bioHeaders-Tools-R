#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
#
# Verify the vendored Rust lane (src/rust) against its own provenance record
# (Tools-R #28 review round 1, Copilot finding 5). Complements
# tools/check_vendoring.R (which audits the DATA vendoring): this audits the
# CODE vendoring that the engine staticlib is built from.
#
# Checks, all fail-loud:
#   1. the on-disk engine file set equals the recorded manifest exactly
#      (nothing missing, nothing extra, no unlisted new files);
#   2. every recorded file's SHA-256 and byte length match on disk;
#   3. files marked tag-identical / narrowed-from-tag carry a tag digest, and
#      only files in engine.narrowing.files_changed may differ from the tag;
#   4. vendor.tar.xz and Cargo.lock match the recorded digests.
#
# Usage:  Rscript tools/check_rust_vendoring.R [path/to/src/rust]
# Exit 0 with a summary, or exit 1 listing every problem.

# Keep the implementation in the packaged test helper: tools/ is excluded by
# .Rbuildignore, but R CMD check must still execute this same guard.
source("tests/testthat/helper-rust-vendoring.R")

if (!interactive() && !sys.nframe()) {
  args <- commandArgs(trailingOnly = TRUE)
  root <- if (length(args)) args[[1]] else "src/rust"
  p <- verify_rust_vendoring(root)
  if (length(p)) {
    cat(paste0("rust vendoring problems:\n- ", p, collapse = ""), "\n", sep = "")
    quit(status = 1)
  }
  cat("rust vendoring verified: full engine manifest + archive + lock digests OK\n")
}
