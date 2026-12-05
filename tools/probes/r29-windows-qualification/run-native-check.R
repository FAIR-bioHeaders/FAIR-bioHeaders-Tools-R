#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
# Shared harness for the r29-windows probe: run-windows-qualification.R passes
#   Rscript <this-file> <installed-lib-dir> <outside-cwd>
# and each check prints its own OK marker. Kept separate from the probe itself
# so the acceptance snippets are plain files under review, not nested strings.

args <- commandArgs(trailingOnly = TRUE)
lib <- args[[1]]; outside <- args[[2]]
.libPaths(c(lib, .libPaths()))
setwd(outside)
stopifnot(dir.exists(file.path(lib, "FAIRbioHeadersTools")))
stopifnot(identical(normalizePath(find.package("FAIRbioHeadersTools", lib.loc = lib)),
                    normalizePath(file.path(lib, "FAIRbioHeadersTools"))))

# NOTE: system2(env=) is ignored on Windows; the check selector arrives as
# argument 3 (env kept as a Linux-dev convenience fallback only).
CHECK <- tolower(if (length(args) >= 3L) args[[3]] else Sys.getenv("BH_WIN_CHECK"))
if (!nzchar(CHECK)) stop("no check selected")

if (CHECK == "vectors") {
  library(FAIRbioHeadersTools, lib.loc = lib)
  EXP <- c(
    "c672b8d1ef56ed28ab87c3622c5114069bdd3ad7b8f9737498d0c01ecef0967a",
    "53048e2681941ef99b2e29b76b4c7dabe4c2d0c634fc6d46e0e2f13107e7af23",
    "fd2fa37b3273cbb23bfdc2f3538c91e427b530ed4f414de9f66c20b89077caf5",
    "10baad1713566ac2333467bddb0597dec9066120dd72ac2dcb8394221dcbe43d",
    "daca0762a6678e4e26cb8a893d71d72cf3239e29cc837629590b84625dec14af",
    "8ddf596f39728a119ab2ddf627cc7acea87e6f7cb9c0bb29c0d86f26bf862007",
    "02f75af40e13284b663cd5ce3b0709ad0082f5e4ea406a387c95b87a7e459f37")
  ins <- list(raw(0), charToRaw("abc"),
              charToRaw("the quick brown fox jumps over the lazy dog"),
              as.raw(0L), as.raw(c(0, 1, 2)),
              as.raw(c(0x80, 0x81, 0xff, 0x00, 0x41)),
              as.raw(rep_len(0:255L, 1000003L)))
  got <- vapply(ins, function(b) bh_sha512_256(b, "hex"), "")
  stopifnot(identical(got, EXP))
  b64 <- bh_sha512_256_b64(ins[[2]])
  stopifnot(grepl("^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$", b64), nchar(b64) == 44L)
  stopifnot(length(bh_sha512_256(ins[[1]], "raw")) == 32L)
  be <- FAIRbioHeadersTools:::bh_digest_backend()
  stopifnot(be$backend == "rust/extendr/fair-bioheaders-tools",
            be$probe_b64 == "Nb20OjIsPjYdc/VybIo3Uv6BQ0KZsg23Q75LkRPoVaQ=")
  cat("VECTORS-OK\n")
}

if (CHECK == "registration") {
  library(FAIRbioHeadersTools, lib.loc = lib)
  dll <- getLoadedDLLs()[["FAIRbioHeadersTools"]]
  need_c <- c("digest", "digest_len", "stream_new", "stream_scan",
              "stream_update", "stream_value", "selftest", "gz_open", "gz_read", "gz_close")
  ns <- asNamespace("FAIRbioHeadersTools")
  registered <- getDLLRegisteredRoutines(dll)$.Call
  stopifnot(all(c(need_c, "bh_extendr") %in% names(registered)))
  c_ok <- all(vapply(paste0("C_", need_c), function(s) !is.null(get0(s, envir = ns)), TRUE))
  # Rust lane reachable through the registered dispatcher (the only lookup
  # channel that exists identically on Windows): C_bh_extendr present AND a
  # live probe roundtrip returns the engine constant.
  disp_ok <- !is.null(get0("C_bh_extendr", envir = ns))
  be <- FAIRbioHeadersTools:::bh_digest_backend()
  stopifnot(c_ok, disp_ok,
            be$probe_b64 == "Nb20OjIsPjYdc/VybIo3Uv6BQ0KZsg23Q75LkRPoVaQ=")
  cat("REGISTRATION-OK\n")
}

if (CHECK == "loadunload") {
  library(FAIRbioHeadersTools, lib.loc = lib)
  a <- bh_sha512_256_b64(charToRaw("abc"))
  package_path <- find.package("FAIRbioHeadersTools", lib.loc = lib)
  detach("package:FAIRbioHeadersTools", unload = TRUE)
  stopifnot(!"FAIRbioHeadersTools" %in% loadedNamespaces())
  # Also remove R's library.dynam bookkeeping; plain dyn.unload leaves a stale
  # DllInfo entry that can be reused (and fail) on namespace reload.
  if ("FAIRbioHeadersTools" %in% names(getLoadedDLLs())) {
    library.dynam.unload("FAIRbioHeadersTools", package_path)
  }
  stopifnot(!"FAIRbioHeadersTools" %in% names(getLoadedDLLs()))
  gc()
  library(FAIRbioHeadersTools, lib.loc = lib)
  b <- bh_sha512_256_b64(charToRaw("abc"))
  stopifnot(identical(a, b), a == "UwSOJoGUHvmbLim3a0x9q+TC0MY0/G1G4OLxMQfnryM=")
  cat("LOAD-UNLOAD-OK\n")
}

if (CHECK == "missing") {
  # do NOT library()/loadNamespace first: a cached namespace would mask the
  # missing-DLL refusal we are trying to demonstrate. Locate files only.
  f <- normalizePath(system.file(package = "FAIRbioHeadersTools", lib.loc = lib))
  stopifnot(nzchar(f))
  badlib <- tempfile("badlib")
  dir.create(badlib, recursive = TRUE)
  dest <- file.path(badlib, "FAIRbioHeadersTools")
  stopifnot(isTRUE(file.copy(f, badlib, recursive = TRUE)))
  # platform-native compiled loader (dll on Windows, so elsewhere); the probe
# targets Windows but stays honest when smoke-run on other platforms.
dlls <- list.files(file.path(dest, "libs"), pattern = "[.](dll|so|dylib)$",
                   full.names = TRUE, recursive = TRUE)
  stopifnot(length(dlls) >= 1L)
  stopifnot(all(file.rename(dlls, paste0(dlls, ".disabled"))))
  err <- tryCatch({
    loadNamespace("FAIRbioHeadersTools", lib.loc = badlib)
    NA_character_
  }, error = function(cond) conditionMessage(cond))
  stopifnot(!is.na(err))
  cat("MISSING-ARTIFACT-REFUSED:", substr(gsub("[[:space:]]+", " ", err), 1, 200), "\n")
}

if (!CHECK %in% c("vectors", "registration", "loadunload", "missing")) stop("unknown native check")
