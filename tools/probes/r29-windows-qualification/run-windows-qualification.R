#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
#
# r29 WINDOWS native qualification — the first REAL Windows/Rtools receipt for
# the packaged Rust lane (Tools-R #29 packaging; continues the landed R #44 at
# 2f29d94). This is NOT the mocked configuration selftest
# (tools/selftest_windows_config.R) and NOT a Linux/macOS substitution:
# everything recorded here executed natively on the Windows runner and
# toolchain identified in the receipt.
#
# Scope discipline (kept explicitly separate):
#   * This qualifies the PACKAGING path on Windows: exact source package build,
#     vendored engine source + Cargo.lock verification, configure.win GNU
#     target selection, offline cargo build inside R CMD INSTALL, install into
#     an isolated library, and the EXISTING R-native acceptance checks
#     (SHA-512/256 externally anchored vectors, routine registration, load/
#     unload, missing-artifact refusal).
#   * It does NOT re-run the full #28 semantic suite (Linux/macOS CI owns
#     that), does NOT touch CRAN submission (R #31), and makes NO G1 or
#     cutover claim.
#   * Receipt accounting follows the #43 rule: a closed REQUIRED case set;
#     missing, extra, duplicate or failed cases all force FAIL.
#
# Run on a windows runner from the repository root (the workflow does
# `Rscript tools/probes/r29-windows-qualification/run-windows-qualification.R`).

ts_utc <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
script_dir <- tryCatch(dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))),
                       error = function(e) getwd())
repo_root <- normalizePath(file.path(script_dir, "..", "..", ".."), mustWork = TRUE)
out_path <- file.path(script_dir, "receipt-windows.json")
setwd(repo_root)

sha256_f <- function(f) unname(digest::digest(f, algo = "sha256", file = TRUE))
cap <- function(cmd, args, env = character()) {
  e <- character()
  if (length(env)) for (kv in env) {
    k <- sub("=.*$", "", kv); vlv <- sub("^[^=]*=", "", kv)
    e <- c(e, setNames(vlv, k))
  }
  o <- suppressWarnings(system2(cmd, args, stdin = "", stdout = TRUE, stderr = TRUE, env = e))
  st <- attr(o, "status"); if (is.null(st)) st <- 0L
  list(status = as.integer(st), out = paste(o, collapse = "\n"))
}

receipt <- list(
  kind = "r29-windows-native-qualification",
  issue = "FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#29",
  base = list(
    repository = "FAIR-bioHeaders/FAIR-bioHeaders-Tools-R",
    start_ref = "2f29d94 (merged R #44) or its descendant; exact HEAD recorded below"
  ),
  started_utc = ts_utc(),
  tests = list()
)

add_test <- function(name, ok, detail = list()) {
  dup <- vapply(receipt$tests, function(t) identical(t$name, name), logical(1))
  if (any(dup)) {
    receipt$tests[[length(receipt$tests) + 1]] <<- c(list(name = name, ok = FALSE, duplicate = TRUE), detail)
    return(invisible(FALSE))
  }
  receipt$tests[[length(receipt$tests) + 1]] <<- c(list(name = name, ok = isTRUE(ok)), detail)
  cat(sprintf("%-46s %s\n", name, if (isTRUE(ok)) "PASS" else "FAIL"))
  invisible(isTRUE(ok))
}

## ---------------------------------------------------------------- environment
rver <- R.version.string
plat <- R.version$platform
sysname <- cap("cmd", c("/c", "ver"))$out
arch_os <- Sys.info()[c("sysname", "release", "machine")]
make <- Sys.which("make")
rtools_home <- Sys.getenv("RTOOLS_HOME", Sys.getenv("R_TOOLSHOME", ""))
rustc <- cap("rustc", c("-vV"))$out
cargo <- cap("cargo", "-V")$out
rustup_targets <- cap("rustup", c("target", "list", "--installed"))$out
host_triple <- sub("^host: *", "", grep("^host:", rustc, value = TRUE)[1])
add_test("environment_native_windows",
         grepl("MINGW|MSYS_NT|Windows", paste(arch_os[["sysname"]], arch_os[["release"]], sep = " ")) &&
           grepl("windows", plat),
         # make IS resolved from R (Rtools via registry), not necessarily PATH;
         # its location is recorded, not assumed.
         list(sysinfo = paste(names(arch_os), arch_os, sep = "=", collapse = "; "),
              r_version = rver, r_platform = plat, make = make,
              rtools_home = rtools_home, cmd_ver = trimws(sysname[length(sysname)]),
              runner = Sys.getenv("RUNNER_OS"), runner_image = Sys.getenv("ImageOS")))
add_test("toolchain_identities_recorded",
         grepl("^release: ", paste(rustc, collapse = "\n")) && grepl("^cargo ", paste(cargo, collapse = "\n")) &&
           nzchar(host_triple),
         list(rustc_vV = gsub("\r?\n", " | ", paste(rustc, collapse = " ")),
              cargo_v = trimws(paste(cargo, collapse = "")),
              host_triple = host_triple,
              installed_targets = gsub("\r?\n", ",", paste(rustup_targets, collapse = ","))))

git_head <- trimws(cap("git", c("rev-parse", "HEAD"))$out)
git_describe <- trimws(cap("git", c("describe", "--always", "--dirty"))$out)
receipt$commit <- list(head = git_head, describe = git_describe)

## ------------------------------------------------- vendored source + lock gate
source(file.path("tools", "check_rust_vendoring.R"), local = TRUE)
probs <- verify_rust_vendoring(file.path("src", "rust"))
add_test("vendored_source_manifest_verified",
         length(probs) == 0,
         list(engine_files = if (file.exists(file.path("src", "rust", "PROVENANCE-RUST.json")))
              jsonlite::fromJSON(file.path("src", "rust", "PROVENANCE-RUST.json"))$engine$manifest_files else NA,
              problems = if (length(probs)) probs else "none (92-file set, digests, sizes, narrowing exception, archive+lock)"))

## ------------------------------------------------------ exact source package
tar_out <- file.path(tempdir(), "winbuild")
dir.create(tar_out, showWarnings = FALSE)
R_BIN <- file.path(R.home("bin"), "R.exe")
b <- cap(R_BIN, c("CMD", "build", "--no-build-vignettes", paste0("--output=", tar_out), "."))
tarball <- list.files(tar_out, pattern = "\\.tar\\.gz$", full.names = TRUE)
add_test("source_package_built", length(tarball) == 1 && b$status == 0L,
         list(build_log_tail = tail(strsplit(b$out, "\n")[[1]], 4), status = b$status))
if (length(tarball)) {
  pkg_sha <- sha256_f(tarball[1])
  receipt$source_package <- list(file = basename(tarball[1]), bytes = file.info(tarball[1])$size, sha256 = pkg_sha)
  ex <- file.path(tar_out, "extract"); dir.create(ex, showWarnings = FALSE)
  utils::untar(tarball[1], exdir = ex)
  inner <- file.path(ex, "FAIRbioHeadersTools")
  add_test("source_package_contains_packaged_rust_lane",
           length(tarball) == 1 && all(file.exists(file.path(inner, c("src/rust/vendor.tar.xz", "src/rust/PROVENANCE-RUST.json",
                                              "src/rust/Cargo.lock", "tests/testthat/helper-rust-vendoring.R")))) &&
             !dir.exists(file.path(inner, "tools")),
           list(shipped = "vendor archive, provenance, lock, packaged helper; tools/ correctly absent"))
}

## ------------------------------------------------- install into isolated lib
lib <- file.path(tempdir(), "winlib"); dir.create(lib, showWarnings = FALSE)
inst <- if (length(tarball)) {
  cap(R_BIN, c("CMD", "install", "--library", lib,
               "--no-multiarch", "--no-byte-compile", tarball[1]))
} else {
  list(status = 99L, out = "no source package produced")
}
itext <- strsplit(inst$out, "\n")[[1]]
add_test("install_isolated_library_exit0",
         length(tarball) == 1 && inst$status == 0L,
         list(status = inst$status, tail = paste(tail(itext, 5), collapse = " | ")))
conf_line <- grep("configure.win: host=", itext, value = TRUE)
add_test("configure_win_gnu_target_selected",
         length(tarball) == 1 && length(conf_line) > 0 && any(grepl("x86_64-pc-windows-gnu", conf_line)),
         list(line = if (length(conf_line)) conf_line[1] else paste(tail(itext, 10), collapse = " | "),
              meaning = "the generated Makevars pinned the Rtools-compatible GNU target (or the run failed loudly upstream; MSVC-only acceptance would be a FAIL here)"))

## -------------------------------------------- EXISTING R-native acceptance on Windows
outside <- file.path(tempdir(), "outside"); dir.create(outside, showWarnings = FALSE)
VECT <- c(
  "c672b8d1ef56ed28ab87c3622c5114069bdd3ad7b8f9737498d0c01ecef0967a", # ""
  "53048e2681941ef99b2e29b76b4c7dabe4c2d0c634fc6d46e0e2f13107e7af23", # "abc"
  "fd2fa37b3273cbb23bfdc2f3538c91e427b530ed4f414de9f66c20b89077caf5", # fox
  "10baad1713566ac2333467bddb0597dec9066120dd72ac2dcb8394221dcbe43d", # NUL
  "daca0762a6678e4e26cb8a893d71d72cf3239e29cc837629590b84625dec14af", # 00 01 02
  "8ddf596f39728a119ab2ddf627cc7acea87e6f7cb9c0bb29c0d86f26bf862007", # 80 81 FF 00 41
  "02f75af40e13284b663cd5ce3b0709ad0082f5e4ea406a387c95b87a7e459f37"  # 1,000,003 ramp
)
inputs_r <- c('list(raw(0), charToRaw("abc"), charToRaw("the quick brown fox jumps over the lazy dog"),
  as.raw(0L), as.raw(c(0,1,2)), as.raw(c(0x80,0x81,0xff,0x00,0x41)),
  as.raw(rep_len(0:255L, 1000003L)))')
rvec <- paste0('EXP <- c(', paste0('"', VECT, '"', collapse = ","), ')\n', '
library(FAIRbioHeadersTools)
ins <- ', inputs_r, '
got <- vapply(ins, function(b) bh_sha512_256(b, "hex"), "")
stopifnot(identical(got, EXP))
# canonical rule-R4 base64 shape + raw/encoding identities on the abc vector
b64 <- bh_sha512_256_b64(ins[[2]])
stopifnot(grepl("^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]$", b64), nchar(b64) == 44L)
stopifnot(length(bh_sha512_256(ins[[1]], "raw")) == 32L)
# backend probe identity (same constant as the load-time gate)
be <- FAIRbioHeadersTools:::bh_digest_backend()
stopifnot(be$backend == "rust/extendr/fair-bioheaders-tools",
          be$probe_b64 == "Nb20OjIsPjYdc/VybIo3Uv6BQ0KZsg23Q75LkRPoVaQ=")
cat("VECTORS-OK\\n")')
run_lines <- function(txt) {
  f <- tempfile(fileext = ".R"); writeLines(txt, f)
  o <- cap(file.path(R.home("bin"), "Rscript"),
           c("--vanilla", "--no-site-file", "-e",
             sprintf(".libPaths(c('%s', .libPaths())); setwd('%s')",
                     gsub("\\\\", "/", lib), gsub("\\\\", "/", outside)), f))
  list(status = o$status, out = o$out)
}
v <- run_lines(rvec)
add_test("sha512_256_external_vectors_native_windows",
         v$status == 0L && grepl("VECTORS-OK", v$out, fixed = TRUE),
         list(status = v$status, out = substr(v$out, 1, 400)))

reg <- run_lines('
library(FAIRbioHeadersTools)
dll <- getLoadedDLLs()[["FAIRbioHeadersTools"]]
need_c <- c("digest","digest_len","stream_new","stream_scan","stream_update","stream_value","selftest")
c_ok <- all(vapply(paste0("C_", need_c), function(s) !is.null(get0(s, envir = asNamespace("FAIRbioHeadersTools"))), TRUE))
w_ok <- all(vapply(c("wrap__digest_sha512_256_b64","wrap__digest_sha512_256_raw",
                     "wrap__digest_sha512_256_hex","wrap__backend_probe"),
                   function(s) inherits(try(getNativeSymbolInfo(s, PACKAGE = dll), silent = TRUE), "NativeSymbolInfo"), TRUE))
stopifnot(c_ok, w_ok)
cat("REGISTRATION-OK\\n")')
add_test("routine_registration_complete",
         reg$status == 0L && grepl("REGISTRATION-OK", reg$out, fixed = TRUE),
         list(status = reg$status, out = substr(reg$out, 1, 300)))

lu <- run_lines('
library(FAIRbioHeadersTools)
a <- bh_sha512_256_b64(charToRaw("abc"))
detach("package:FAIRbioHeadersTools", unload = TRUE)
gc()
library(FAIRbioHeadersTools)
b <- bh_sha512_256_b64(charToRaw("abc"))
stopifnot(identical(a, b), a == "UwSOJoGUHvmbLim3a0x9q+TC0MY0/G1G4OLxMQfnryM=")
cat("LOAD-UNLOAD-OK\\n")')
add_test("load_unload_reload_clean",
         lu$status == 0L && grepl("LOAD-UNLOAD-OK", lu$out, fixed = TRUE),
         list(status = lu$status, out = substr(lu$out, 1, 300)))

miss <- run_lines(sprintf('
badlib <- tempfile("badlib"); dir.create(file.path(badlib, "FAIRbioHeadersTools"), recursive = TRUE)
f <- system.file(package = "FAIRbioHeadersTools")
files <- list.files(f, full.names = TRUE, recursive = TRUE)
for (rel in sub(paste0("^", f, "/"), "", files, perl = TRUE)) {
  src <- file.path(f, rel); dst <- file.path(badlib, "FAIRbioHeadersTools", rel)
  dir.create(dirname(dst), showWarnings = FALSE, recursive = TRUE)
  if (dir.exists(src)) dir.create(dst, showWarnings = FALSE, recursive = TRUE) else file.copy(src, dst, overwrite = TRUE)
}
dll <- list.files(file.path(badlib, "FAIRbioHeadersTools", "libs"), pattern = "\\\\.dll$", full.names = TRUE, recursive = TRUE)
stopifnot(length(dll) >= 1)
file.rename(dll, paste0(dll, ".disabled"))
e <- tryCatch({
  loadNamespace("FAIRbioHeadersTools", lib.loc = badlib)
  NA_character_
}, error = function(cond) conditionMessage(cond))
stopifnot(!is.na(e), grepl("not loaded|\\bDLL\\b|shared library|FAIRbioHeadersTools", e, ignore.case = TRUE))
cat("MISSING-ARTIFACT-REFUSED:", substr(gsub("\\s+", " ", e), 1, 160), "\\n")'))
add_test("missing_artifact_refuses_load",
         miss$status == 0L && grepl("MISSING-ARTIFACT-REFUSED", miss$out, fixed = TRUE),
         list(status = miss$status, out = substr(miss$out, 1, 320)))

## ------------------------------------------------ receipt self-accounting gate
REQUIRED <- sort(c(
  "environment_native_windows", "toolchain_identities_recorded",
  "vendored_source_manifest_verified", "source_package_built",
  "source_package_contains_packaged_rust_lane", "install_isolated_library_exit0",
  "configure_win_gnu_target_selected", "sha512_256_external_vectors_native_windows",
  "routine_registration_complete", "load_unload_reload_clean",
  "missing_artifact_refuses_load", "negative_control_receipt_summary_fail_closed"
))
evaluate_summary <- function(tests, required) {
  names <- vapply(tests, function(t) t$name, "")
  oks <- vapply(tests, function(t) isTRUE(t$ok), logical(1))
  dup <- anyDuplicated(names) > 0
  missing_required <- setdiff(required, names)
  unexpected_names <- setdiff(names, required)
  counts_ok <- length(tests) == length(required) && length(unexpected_names) == 0
  status <- if (length(tests) > 0 && length(missing_required) == 0 && !dup &&
                all(oks) && counts_ok) "PASS" else "FAIL"
  list(status = status, total = length(tests), passed = sum(oks), failed = sum(!oks),
       missing_required = missing_required, unexpected_names = unexpected_names,
       counts_ok = counts_ok, has_duplicates = dup)
}
neg_cases <- Filter(function(t) !identical(t$name, "install_isolated_library_exit0"), receipt$tests)
neg <- evaluate_summary(neg_cases, REQUIRED)
add_test("negative_control_receipt_summary_fail_closed", neg$status == "FAIL",
         list(control = "required case removed from the case list must force FAIL",
              control_status = neg$status, missing = paste(neg$missing_required, collapse = ",")))

summary <- evaluate_summary(receipt$tests, REQUIRED)
receipt$tests_order <- vapply(receipt$tests, function(t) t$name, "")
receipt$summary <- summary
receipt$status <- summary$status
receipt$finished_utc <- ts_utc()
receipt$scope_note <- "Native Windows/Rtools packaging qualification only. The full #28 semantic suite, macOS/Linux acceptance and CRAN/G1 matters are out of scope and unchanged by this receipt; no dependency retirement is claimed. Mocked controls (tools/selftest_windows_config.R) are a different artifact and are NOT represented here."
jsonlite::write_json(receipt, out_path, auto_unbox = TRUE, pretty = TRUE)
cat("\nWINDOWS QUALIFICATION STATUS:", summary$status,
    sprintf("(%d/%d)", summary$passed, summary$total), "\n")
if (!identical(summary$status, "PASS")) quit(status = 1)
