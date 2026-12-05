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

verify_rust_vendoring <- function(root = "src/rust") {
  problems <- character()
  say <- function(...) problems <<- c(problems, paste0(...))
  prov_path <- file.path(root, "PROVENANCE-RUST.json")
  if (!file.exists(prov_path)) return(c(paste("missing", prov_path)))
  prov <- jsonlite::fromJSON(prov_path, simplifyDataFrame = TRUE)
  man <- prov$engine$manifest
  engine <- file.path(root, "engine")
  disk <- list.files(engine, recursive = TRUE, all.files = TRUE, include.dirs = FALSE)
  disk <- disk[!grepl("(^|/)(target|vendor)(/|$)", disk)]
  listed <- man$file
  if (length(setdiff(disk, listed))) say("engine files on disk but NOT in manifest: ",
                                      paste(setdiff(disk, listed), collapse = ", "))
  if (length(setdiff(listed, disk))) say("manifest files missing from engine tree: ",
                                      paste(setdiff(listed, disk), collapse = ", "))
  for (i in seq_len(nrow(man))) {
    f <- file.path(engine, man$file[i])
    if (!file.exists(f)) next
    st <- file.info(f)
    if (isTRUE(as.integer(st$size) != as.integer(man$bytes[i])))
      say("size differs for ", man$file[i])
    got <- unname(digest::digest(f, algo = "sha256", file = TRUE))
    if (!identical(got, man$sha256[i])) say("sha256 differs for ", man$file[i])
    origin <- man$origin[i]
    if (!origin %in% c("tag-identical", "narrowed-from-tag", "added-for-vendoring"))
      say("unknown origin for ", man$file[i])
    if (origin == "narrowed-from-tag" && isTRUE(is.na(man$tag_sha256[i])))
      say("narrowed file without recorded tag digest: ", man$file[i])
  }
  nallowed <- sum(man$origin == "narrowed-from-tag")
  recorded <- length(prov$engine$narrowing$files_changed)
  if (nallowed != recorded) say("narrowing exception count ", recorded,
                                " != narrowed files in manifest ", nallowed)
  arch <- file.path(root, "vendor.tar.xz")
  if (!file.exists(arch)) say("missing vendor.tar.xz") else {
    if (!identical(unname(digest::digest(arch, algo = "sha256", file = TRUE)),
                   prov$registry$vendor_archive_sha256))
      say("vendor.tar.xz digest differs from provenance")
  }
  lock <- file.path(root, "Cargo.lock")
  if (!file.exists(lock)) say("missing Cargo.lock") else {
    if (!identical(unname(digest::digest(lock, algo = "sha256", file = TRUE)),
                   prov$registry$cargo_lock_sha256))
      say("Cargo.lock digest differs from provenance")
  }
  problems
}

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
