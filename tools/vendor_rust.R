#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
# Record the existing adapter lock/archive plus the COMPLETE pinned engine tree.
# Usage: Rscript tools/vendor_rust.R --record <Tools-checkout>
# Cargo vendoring is a separate deliberate step, never performed by this script.
# The only permitted engine modification is removing CAPI/Python workspace members.
args <- commandArgs(trailingOnly=TRUE)
if (length(args) != 2L || args[1L] != "--record")
  stop("usage: vendor_rust.R --record <Tools-checkout>")
source("tests/testthat/helper-rust-vendoring.R")
root <- "src/rust"
prov <- jsonlite::fromJSON(file.path(root, "PROVENANCE-RUST.json"))
tools <- normalizePath(args[2L], mustWork=TRUE)
git <- function(args, ...) {
  out <- system2("git", c("-C", shQuote(tools), args), ...)
  if (!is.null(attr(out,"status")) && attr(out,"status") != 0L) stop("git failed")
  if (is.numeric(out) && out != 0L) stop("git failed")
  out
}
commit <- prov$engine$commit
if (length(commit)!=1L || !grepl("^[0-9a-f]{40}$",commit)) stop("invalid engine commit")
tag_commit <- git(c("rev-parse", shQuote(paste0(prov$engine$tag,"^{commit}"))), stdout=TRUE)
if (!identical(tag_commit,commit)) stop("engine tag does not resolve to recorded commit")
paths <- c("Cargo.toml", "Cargo.lock",
           "crates/fair-bioheaders-tools", "crates/fair-bioheaders-tools-bundles")
expected <- sort(git(c("ls-tree", "-r", "--name-only", commit, "--", paths), stdout=TRUE), method="radix")
actual <- sort(list.files(file.path(root,"engine"),recursive=TRUE,all.files=TRUE),method="radix")
if (!length(expected) || !identical(expected,actual)) stop("engine snapshot file set differs from pinned tree")
sha <- function(f) unname(digest::digest(f,algo="sha256",file=TRUE))
source_hashes <- vapply(expected, function(f) {
  tmp <- tempfile(); on.exit(unlink(tmp),add=TRUE)
  git(c("show",shQuote(paste0(commit,":",f))),stdout=tmp)
  if (f == "Cargo.toml") {
    bytes <- readBin(tmp,"raw",n=file.info(tmp)$size)
    narrowed <- gsub('    "crates/fair-bioheaders-tools-capi",\n', "", rawToChar(bytes),fixed=TRUE)
    narrowed <- gsub('    "crates/fair-bioheaders-tools-python",\n', "", narrowed,fixed=TRUE)
    local <- readBin(file.path(root,"engine",f),"raw",n=file.info(file.path(root,"engine",f))$size)
    if (!identical(charToRaw(narrowed),local)) stop("unapproved workspace modification")
  } else if (!identical(sha(tmp),sha(file.path(root,"engine",f)))) {
    stop("engine snapshot differs from pinned source: ",f)
  }
  sha(tmp)
}, "")
prov$engine$manifest <- data.frame(file=actual,
  sha256=unname(vapply(file.path(root,"engine",actual),sha,"")),
  bytes=unname(file.info(file.path(root,"engine",actual))$size),
  origin=ifelse(actual=="Cargo.toml","narrowed-from-tag","tag-identical"),
  tag_sha256=unname(source_hashes),stringsAsFactors=FALSE)
prov$engine$manifest_files <- length(actual)
prov$engine$engine_tree_sha256_sorted_paths <- rust_manifest_digest(prov$engine$manifest)
prov$engine$tree_digest_recipe <- "SHA-256 of sorted UTF-8 '<sha256>  <relative path>\\n' rows, including final newline"
prov$engine$narrowing$files_changed <- "Cargo.toml"
prov$registry$vendor_archive_sha256 <- sha(file.path(root,"vendor.tar.xz"))
prov$registry$cargo_lock_sha256 <- sha(file.path(root,"Cargo.lock"))
writeLines(jsonlite::toJSON(prov,auto_unbox=TRUE,pretty=2),file.path(root,"PROVENANCE-RUST.json"))
stopifnot(length(verify_rust_vendoring(root))==0L)
cat("Verified and recorded",length(actual),"pinned engine files; complete set/count and tree hash\n")
