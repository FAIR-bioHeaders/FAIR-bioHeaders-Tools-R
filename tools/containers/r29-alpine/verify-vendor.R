# Vendored Rust lane verification for the Linux slice.
# Anchors: (1) the packaged helper's structural check, (2) vendor.tar.xz and
# src/rust/Cargo.lock digests vs the PROVENANCE-RUST registry AND the git
# object DB, (3) every engine manifest file's sha256 against BOTH the git
# object at HEAD:src/rust/engine/<file> and the exported working tree.
# NOTE: git bytes are captured with system2(stdout=) — R's system(
# ignore.stdout=TRUE) appends its own >/dev/null and silently empties any
# internal redirect (observed: exit 0, 0 bytes).
args <- commandArgs(trailingOnly = TRUE)
repo <- args[[1]]; src <- args[[2]]
suppressPackageStartupMessages({library(digest); library(jsonlite)})
sha256_f <- function(f) unname(digest(f, algo = "sha256", file = TRUE))
git_blob <- function(rev) {
  obj <- tempfile()
  st <- system2("git", c("-C", repo, "cat-file", "blob", rev),
                stdout = obj, stderr = "/dev/null")
  if (st != 0 || !file.exists(obj) || file.info(obj)$size == 0) return(NULL)
  obj
}

source(file.path(src, "tests/testthat/helper-rust-vendoring.R"), local = TRUE)
probs <- verify_rust_vendoring(file.path(src, "src/rust"))

prov <- fromJSON(file.path(src, "src/rust/PROVENANCE-RUST.json"))
man <- prov$engine$manifest
reg <- prov$registry

for (spec in list(c("src/rust/vendor.tar.xz", reg$vendor_archive_sha256),
                  c("src/rust/Cargo.lock", reg$cargo_lock_sha256))) {
  obj <- git_blob(paste0("HEAD:", spec[[1]]))
  if (is.null(obj)) { probs <- c(probs, paste("git object missing:", spec[[1]])); next }
  if (!identical(sha256_f(obj), spec[[2]])) probs <- c(probs, paste("git-vs-registry:", spec[[1]]))
  wf <- file.path(src, spec[[1]])
  if (!file.exists(wf) || !identical(sha256_f(wf), spec[[2]]))
    probs <- c(probs, paste("working-vs-registry:", spec[[1]]))
}

checked <- 0L
for (i in seq_len(nrow(man))) {
  obj <- git_blob(paste0("HEAD:src/rust/engine/", man$file[i]))
  if (is.null(obj)) { probs <- c(probs, paste("git object missing:", man$file[i])); next }
  if (!identical(sha256_f(obj), man$sha256[i])) { probs <- c(probs, paste("object digest:", man$file[i])); next }
  wf <- file.path(src, "src/rust/engine", man$file[i])
  if (!file.exists(wf) || !identical(sha256_f(wf), man$sha256[i]))
    probs <- c(probs, paste("working digest:", man$file[i]))
  else checked <- checked + 1L
}
cat("VENDOR-VERIFY manifest_files:", nrow(man), "| object+working-verified:", checked,
    "| problems:", if (length(probs)) paste(probs, collapse = "; ") else "none", "\n")
if (length(probs) || checked != nrow(man)) stop("vendored lane verification failed")
cat("VENDOR-OK\n")
