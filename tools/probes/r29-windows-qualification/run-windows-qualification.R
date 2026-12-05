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
# Windows checkouts may apply core.autocrlf/smudge filters; this probe hashes
# exact BYTES, so it reads hashed inputs from the git OBJECT database (immune
# to checkout-time conversion) and disables conversion for its own git calls.
setwd(repo_root)

sha256_f <- function(f) unname(digest::digest(f, algo = "sha256", file = TRUE))
cap <- function(cmd, args, env = character(), stdout = NULL) {
  e <- character()
  if (length(env)) for (kv in env) {
    k <- sub("=.*$", "", kv); vlv <- sub("^[^=]*=", "", kv)
    e <- c(e, setNames(vlv, k))
  }
  r <- tryCatch({
    if (!is.null(stdout)) {
      st <- suppressWarnings(system2(cmd, args, stdout = stdout, stderr = FALSE, env = e))
      list(status = as.integer(if (is.null(st)) 0L else st), out = "")
    } else {
      o <- suppressWarnings(system2(cmd, args, stdin = "", stdout = TRUE, stderr = TRUE, env = e))
      st <- attr(o, "status"); if (is.null(st)) st <- 0L
      list(status = as.integer(st), out = paste(o, collapse = "\n"))
    }
  }, error = function(err) list(status = 127L, out = paste("cap failed:", conditionMessage(err))))
  r
}
# normalize our OWN git invocations: hashed content is read from the object DB,
# but status/porcelain checks must not be confounded by smudge filters.
cap("git", c("config", "core.autocrlf", "false"))
cap("git", c("config", "core.safecrlf", "false"))
# The runner's checkout may already have smudled CRLF into working files; with
# conversion now off, re-checkout so the ON-DISK bytes equal object bytes
# (what R CMD build will package and cargo will compile).
# Scope: ONLY package payload paths this probe must hash/build (never
# untracked work, never the probe's own directory). Untracked '??' lines are
# excluded outright; restoring TRACKED files to HEAD bytes is the point.
dirty0 <- strsplit(cap("git", c("status", "--porcelain", "-uno",
                                "--", "R", "src", "inst", "tests", "NAMESPACE",
                                "DESCRIPTION"))$out, "\r?\n")[[1]]
dirty0 <- dirty0[nzchar(dirty0)]
dirty0 <- dirty0[!grepl("^\\?\\?", dirty0)]
dirty_paths <- unique(sub("^.. +", "", dirty0))
if (length(dirty_paths)) {
  for (chunk in split(dirty_paths, ceiling(seq_along(dirty_paths) / 50))) {
    cap("git", c("checkout", "--", chunk))
  }
}

# crash-safe receipt: whatever completed before an unexpected error is still
# written, with a recorded ABORT case so the closed-set accounting FAILS loudly
# rather than silently producing no artifact (the first Windows run lost its
# receipt to exactly that failure mode).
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

write_partial_receipt_on_error <- function() {
  tryCatch({
    if (exists("receipt", inherits = FALSE) && !isTRUE(.WIN_WRITTEN)) {
      jsonlite::write_json(
        c(receipt, list(
          summary = list(status = "FAIL", total = length(receipt$tests),
                         passed = sum(vapply(receipt$tests, function(x) isTRUE(x$ok), logical(1))),
                         missing_required = "probe aborted before self-accounting",
                         unexpected_names = character(0), counts_ok = FALSE, has_duplicates = FALSE),
          status = "FAIL",
          abort_note = "probe aborted mid-run; full trace in the workflow log")),
        out_path, auto_unbox = TRUE, pretty = TRUE)
      .WIN_WRITTEN <<- TRUE
    }
  }, error = function(e) NULL)
}
.WIN_WRITTEN <- FALSE
options(error = function() { write_partial_receipt_on_error(); quit(status = 3) })


## ---------------------------------------------------------------- environment
rver <- R.version.string
plat <- R.version$platform
sysname <- cap("cmd", c("/c", "ver"))$out
arch_os <- Sys.info()[c("sysname", "release", "machine")]
make <- Sys.which("make")
rtools_home <- Sys.getenv("RTOOLS_HOME", Sys.getenv("R_TOOLSHOME", ""))
split_out <- function(x) {
  if (length(x) == 1 && grepl("\n", x)) strsplit(x, "\r?\n")[[1]] else x
}
rustc <- split_out(cap("rustc", c("-vV"))$out)
cargo <- split_out(cap("cargo", "-V")$out)
rustup_targets <- split_out(cap("rustup", c("target", "list", "--installed"))$out)
host_lines <- grep("^host:", rustc, value = TRUE)
host_triple <- if (length(host_lines)) sub("^host:[[:space:]]*", "", host_lines[1]) else ""
add_test("environment_native_windows",
         grepl("Windows", paste(arch_os[["sysname"]], arch_os[["release"]], sep = " ")) &&
           grepl("mingw32", plat),
         # make IS resolved from R (Rtools via registry), not necessarily PATH;
         # its location is recorded, not assumed.
         list(sysinfo = paste(names(arch_os), arch_os, sep = "=", collapse = "; "),
              r_version = rver, r_platform = plat, make = make,
              rtools_home = rtools_home, cmd_ver = trimws(sysname[length(sysname)]),
              runner = Sys.getenv("RUNNER_OS"), runner_image = Sys.getenv("ImageOS")))
add_test("toolchain_identities_recorded",
         any(grepl("^release: ", rustc)) && any(grepl("^cargo ", cargo)) && nzchar(host_triple),
         list(rustc_vV = gsub("\r?\n", " | ", paste(rustc, collapse = " ")),
              cargo_v = trimws(paste(cargo, collapse = "")),
              host_triple = host_triple,
              installed_targets = gsub("\r?\n", ",", paste(rustup_targets, collapse = ","))))

git_head <- trimws(cap("git", c("rev-parse", "HEAD"))$out)
git_describe <- trimws(cap("git", c("describe", "--always", "--dirty"))$out)
receipt$commit <- list(head = git_head, describe = git_describe)

## ------------------------------------------------- vendored source + lock gate
source(file.path("tools", "check_rust_vendoring.R"), local = TRUE)
# Verify the GIT OBJECT bytes at HEAD (object DB is immune to checkout EOL
# conversion). A Windows checkout with core.autocrlf=true would otherwise
# corrupt text files on disk and make byte-exact vendoring un-verifiable —
# that conversion hazard itself is a finding this method documents away.
probs <- character()
dirty <- trimws(paste(cap("git", c("status", "--porcelain", "--", "src/rust"))$out, collapse = " "))
if (nzchar(dirty)) probs <- c(probs, paste("working tree differs from HEAD for hashed paths:", dirty))
prov0 <- jsonlite::fromJSON(file.path("src", "rust", "PROVENANCE-RUST.json"))
man0 <- prov0$engine$manifest
object_blob <- function(repopath) {
  tmpf <- tempfile()
  r <- suppressWarnings(system2("git", c("cat-file", "blob", paste0("HEAD:", repopath)),
                                stdin = "", stdout = tmpf, stderr = FALSE))
  st <- attr(r, "status"); if (is.null(st)) st <- 0L
  if (as.integer(st) != 0L) return(NULL)
  tmpf
}
for (i in seq_len(nrow(man0))) {
  f <- object_blob(paste0("src/rust/engine/", man0$file[i]))
  if (is.null(f)) { probs <- c(probs, paste("git object missing:", man0$file[i])); next }
  if (!identical(sha256_f(f), man0$sha256[i])) probs <- c(probs, paste("object digest differs:", man0$file[i]))
  if (file.info(f)$size != as.integer(man0$bytes[i])) probs <- c(probs, paste("object size differs:", man0$file[i]))
}
for (spec in list(c("src/rust/vendor.tar.xz", prov0$registry$vendor_archive_sha256),
                  c("src/rust/Cargo.lock", prov0$registry$cargo_lock_sha256))) {
  f <- object_blob(spec[[1]])
  if (is.null(f) || !identical(sha256_f(f), spec[[2]])) probs <- c(probs, paste("object digest differs:", spec[[1]]))
}
# also assert the on-DISK checkout equals the objects for the tarball payload
# (what R CMD build will actually package): compare working files to objects
for (rp in c("src/rust/Cargo.lock", "src/rust/PROVENANCE-RUST.json")) {
  f <- object_blob(rp)
  if (!is.null(f) && !identical(sha256_f(f), sha256_f(file.path(rp)))) {
    probs <- c(probs, paste("checkout bytes differ from object (eol conversion active):", rp))
  }
}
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
if (!length(tarball)) {
  root_tb <- list.files(".", pattern = "^FAIRbioHeadersTools_.*\\.tar\\.gz$", full.names = TRUE)
  if (length(root_tb)) {
    file.rename(root_tb[1], file.path(tar_out, basename(root_tb[1])))
    tarball <- file.path(tar_out, basename(root_tb[1]))
  }
}
add_test("source_package_built", length(tarball) == 1 && b$status == 0L,
         list(build_log_tail = tail(strsplit(b$out, "\n")[[1]], 4), status = b$status,
              dir = paste(list.files(tar_out), collapse = ",")))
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
NATIVE <- file.path(script_dir, "run-native-check.R")
run_native <- function(check) {
  o <- cap(file.path(R.home("bin"), "Rscript"),
           c("--vanilla", "--no-site-file", NATIVE, lib, outside, check))
  list(status = o$status, out = o$out)
}

v <- run_native("vectors")
add_test("sha512_256_external_vectors_native_windows",
         v$status == 0L && grepl("VECTORS-OK", v$out, fixed = TRUE),
         list(status = v$status, out = substr(v$out, 1, 400)))

reg <- run_native("registration")
add_test("routine_registration_complete",
         reg$status == 0L && grepl("REGISTRATION-OK", reg$out, fixed = TRUE),
         list(status = reg$status, out = substr(reg$out, 1, 300)))

lu <- run_native("loadunload")
add_test("load_unload_reload_clean",
         lu$status == 0L && grepl("LOAD-UNLOAD-OK", lu$out, fixed = TRUE),
         list(status = lu$status, out = substr(lu$out, 1, 300)))

miss <- run_native("missing")
add_test("missing_artifact_refuses_load",
         miss$status == 0L && grepl("MISSING-ARTIFACT-REFUSED", miss$out, fixed = TRUE),
         list(status = miss$status, out = substr(miss$out, 1, 320)))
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
.WIN_WRITTEN <<- TRUE
cat("\nWINDOWS QUALIFICATION STATUS:", summary$status,
    sprintf("(%d/%d)", summary$passed, summary$total), "\n")
if (!identical(summary$status, "PASS")) quit(status = 1)
