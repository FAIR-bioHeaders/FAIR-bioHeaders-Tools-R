#!/usr/bin/env Rscript
# R29 offline vendoring/build qualification (disposable fixture).
# Not a production FH wrapper. No production binding scaffold/cutover.
# Produces machine-readable receipt.json.

ts_utc <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
`%||%` <- function(a,b) if (is.null(a) || length(a)==0 || (is.character(a)&&all(!nzchar(a)))) b else a

args <- commandArgs(trailingOnly = FALSE)
file_arg <- grep("^--file=", args, value = TRUE)
script_dir <- if (length(file_arg)) dirname(normalizePath(sub("^--file=", "", file_arg[1]))) else normalizePath(getwd())
probe_pkg <- file.path(script_dir, "probe-pkg")
out_dir <- file.path(script_dir, "out")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
receipt_path <- file.path(script_dir, "receipt.json")

rust_toolchain <- "1.85.0"
cargo <- function(...) system2("cargo", c(paste0("+", rust_toolchain), ...), stdout = TRUE, stderr = TRUE)
run_cmd <- function(cmd, args, log=NULL, env=character()) {
  if (!is.null(log)) {
    status <- system2(cmd, args, stdout = log, stderr = log, env = env)
  } else {
    out <- system2(cmd, args, stdout = TRUE, stderr = TRUE, env = env)
    status <- attr(out, "status") %||% 0L
    return(list(status=status, out=out))
  }
  list(status=status, log=log)
}

receipt <- list(
  probe = "r29-offline-vendor-qualification",
  issue = "FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#29",
  timestamp_utc = ts_utc(),
  g1_note = "G1 remains gated; this is bounded preparation/qualification evidence only. No production wrapper/cutover.",
  environment = list(
    r_version = R.version.string,
    platform = R.version$platform,
    os = Sys.info()[["sysname"]],
    arch = Sys.info()[["machine"]],
    rust_toolchain = rust_toolchain,
    cargo_version = cargo("--version"),
    rustc_version = system2("rustc", c(paste0("+", rust_toolchain), "--version"), stdout=TRUE, stderr=TRUE)
  ),
  phases = list(),
  tests = list(),
  summary = list()
)

failures <- list()
add_test <- function(name, ok, detail=list()) {
  receipt$tests[[length(receipt$tests)+1]] <<- c(list(name=name, ok=isTRUE(ok)), detail)
  if (!isTRUE(ok)) failures[[length(failures)+1]] <<- name
}

# --- Phase 1: Vendoring (network allowed) ---
rust_src <- file.path(probe_pkg, "src", "rust")
vendor_dir <- file.path(rust_src, "vendor")
vendor_tar <- file.path(rust_src, "vendor.tar.xz")
vendor_cfg <- file.path(rust_src, "vendor-config.toml")
lock_file <- file.path(rust_src, "Cargo.lock")

phase_vendor <- list(name="vendor", network_allowed=TRUE)
lock_file <- file.path(rust_src, "Cargo.lock")
vendor_log <- file.path(out_dir, "vendor.log")
tar_log <- file.path(out_dir, "vendor-tar.log")
tree_file <- file.path(out_dir, "cargo-tree.txt")
skip_vendor <- file.exists(vendor_tar) && dir.exists(vendor_dir) && file.exists(lock_file)
if (skip_vendor) {
  phase_vendor$skipped <- TRUE
  phase_vendor$reason <- "vendor.tar.xz, vendor dir, and Cargo.lock already present; reuse for idempotent rerun"
  vendor_out <- 0L
  tar_status <- 0L
} else {
  phase_vendor$skipped <- FALSE
  lock_status <- system2("cargo", c(paste0("+",rust_toolchain),"generate-lockfile","--manifest-path",file.path(rust_src,"Cargo.toml")), stdout=TRUE, stderr=TRUE)
  phase_vendor$lock_status <- attr(lock_status,"status") %||% 0L
  unlink(vendor_dir, recursive=TRUE)
  vendor_out <- system2("cargo", c(paste0("+",rust_toolchain),"vendor","--locked","--manifest-path",file.path(rust_src,"Cargo.toml"), vendor_dir),
                        stdout=vendor_log, stderr=vendor_log)
  phase_vendor$vendor_status <- vendor_out
  writeLines(c("[source.crates-io]", 'replace-with = "vendored-sources"', "", "[source.vendored-sources]", 'directory = "vendor"'), vendor_cfg)
  tar_status <- system2("tar", c("-C", rust_src, "-cJf", vendor_tar, "vendor"), stdout=tar_log, stderr=tar_log)
  phase_vendor$tar_status <- tar_status
}
# provenance
phase_vendor$vendor_tar_bytes <- if (file.exists(vendor_tar)) file.info(vendor_tar)$size else NA_real_
phase_vendor$vendor_tar_sha256 <- NA_character_
if (file.exists(vendor_tar)) {
  sha <- system2("shasum", c("-a","256", vendor_tar), stdout=TRUE, stderr=TRUE)
  phase_vendor$vendor_tar_sha256 <- sub(" .*","",sha[1])
}
if (file.exists(lock_file)) {
  sha <- system2("shasum", c("-a","256", lock_file), stdout=TRUE, stderr=TRUE)
  phase_vendor$cargo_lock_sha256 <- sub(" .*","",sha[1])
}
tree_out <- system2("cargo", c(paste0("+",rust_toolchain),"tree","--locked","--offline","--manifest-path",file.path(rust_src,"Cargo.toml"),"-e","normal","--prefix","depth"), stdout=tree_file, stderr=TRUE)
phase_vendor$cargo_tree_status <- attr(tree_out,"status") %||% 0L
phase_vendor$cargo_tree_offline <- TRUE
add_test("vendor_artifacts_present", (isTRUE(skip_vendor) || vendor_out == 0) && tar_status == 0 && file.exists(vendor_tar), list(skipped=skip_vendor, bytes=phase_vendor$vendor_tar_bytes, sha256=phase_vendor$vendor_tar_sha256))
add_test("cargo_lock_present", file.exists(lock_file), list(sha256=phase_vendor$cargo_lock_sha256))
receipt$phases$vendor <- phase_vendor

# --- Phase 2: Offline build/install (network disabled by cargo config) ---
offline_log <- file.path(out_dir, "install-offline.log")
lib_dir <- file.path(out_dir, "r-lib")
dir.create(lib_dir, recursive = TRUE, showWarnings = FALSE)
unlink(file.path(probe_pkg, "src", "r28extendrprobe.so"))
unlink(file.path(probe_pkg, "src", "*.o"))
# Ensure vendor.tar.xz is in place (Makevars expects it or vendor dir) - keep tarball, remove extracted vendor dir to force tar extraction path? Keep both for robustness.
# Set CARGO_NET_OFFLINE=true in environment for the R CMD INSTALL; Makevars also sets it.
install_env <- c(paste0("CARGO_NET_OFFLINE=true"), paste0("PATH=", Sys.getenv("PATH")))
install_args <- c("CMD","INSTALL","--no-test-load", paste0("--library=", lib_dir), probe_pkg)
install_status <- system2("R", install_args, stdout=offline_log, stderr=offline_log, env=install_env)
phase_offline <- list(name="offline-install", network_disabled="CARGO_NET_OFFLINE=true + cargo --offline --locked in Makevars; clean CARGOTMP per build",
                      install_status=install_status, log=offline_log, lib=lib_dir)
install_log_txt <- if (file.exists(offline_log)) paste(readLines(offline_log, warn=FALSE), collapse="\n") else ""
add_test("offline_install", install_status == 0, list(status=install_status))
add_test("offline_install_used_offline_flags", grepl("CARGO_NET_OFFLINE=true|--offline --locked|Using offline vendor", install_log_txt), list(evidence="install log contains offline markers"))
receipt$phases$offline_install <- phase_offline

# --- Phase 3: R-native checks on installed package ---
.libPaths(c(lib_dir, .libPaths()))
if (install_status == 0) {
  suppressPackageStartupMessages(library(r28extendrprobe, lib.loc = lib_dir))
  receipt$install$package_version <- as.character(utils::packageVersion("r28extendrprobe"))
  rv <- rust_version_info()
  receipt$rust_info <- as.list(rv)

  # raw bytes
  rb <- as.raw(c(0x41,0x00,0x42,0xff,0x7f))
  got <- echo_raw(rb)
  add_test("raw_echo", identical(got, rb))
  nul_raw <- raw_with_nul()
  add_test("raw_with_nul", identical(nul_raw, as.raw(c(0x41,0x00,0x42,0x00,0x43))))
  add_test("raw_nul_count", count_raw_bytes(nul_raw) == 5L)
  nf <- non_utf8_raw()
  add_test("raw_non_utf8", identical(nf, as.raw(c(0x80,0x81,0xff,0x41,0x00))))
  rt <- roundtrip_raw(as.raw(c(0x80,0x00,0xff)))
  add_test("raw_roundtrip_structured", is.list(rt) && rt$len==3L && rt$nul_count==1L && rt$utf8_ok==FALSE)

  # structured + errors
  ok <- structured_ok()
  add_test("structured_ok", is.list(ok) && ok$status=="ok" && ok$code=="PROBE.OK")
  er <- structured_err_result()
  add_test("structured_err_result", is.list(er) && er$status=="error")
  err <- tryCatch(fail_with_message("boom-from-rust"), error=function(e) e)
  add_test("error_conversion_is_error", inherits(err,"error"), list(message=conditionMessage(err)))

  # cleanup
  p1 <- file.path(out_dir,"cleanup-ok"); p1d <- paste0(p1,".drop"); unlink(c(p1,p1d))
  res1 <- cleanup_probe(p1, FALSE)
  add_test("cleanup_success", is.character(res1) && file.exists(p1d), list(marker=readLines(p1d,warn=FALSE)))
  p2 <- file.path(out_dir,"cleanup-err"); p2d <- paste0(p2,".drop"); unlink(c(p2,p2d))
  err2 <- tryCatch(cleanup_probe(p2, TRUE), error=function(e) e)
  add_test("cleanup_error_drop", inherits(err2,"error") && file.exists(p2d), list(marker=readLines(p2d,warn=FALSE)))

  # panic boundary
  perr <- tryCatch(panic_probe(), error=function(e) e)
  add_test("panic_converted_to_r_error", inherits(perr,"error"), list(message=conditionMessage(perr)))

  # 2^53-1 boundary
  b_ok <- boundary_check_f64(9007199254740991)
  add_test("boundary_2pow53_minus_1_within", isTRUE(b_ok$within_2pow53_minus_1) && !isTRUE(b_ok$exceeds_2pow53_minus_1))
  b_over <- boundary_check_f64(9007199254740992)
  add_test("boundary_2pow53_exceeds", isTRUE(b_over$exceeds_2pow53_minus_1))
  ls_ok <- boundary_roundtrip_i64_string("9007199254740991")
  add_test("boundary_string_within", ls_ok$status=="ok" && isTRUE(ls_ok$within_2pow53_minus_1))
  ls_over <- boundary_roundtrip_i64_string("9007199254740992")
  add_test("boundary_string_exceeds_lossless", ls_over$status=="ok" && isTRUE(ls_over$exceeds_2pow53_minus_1) && identical(ls_over$exact_string,"9007199254740992"))
}

receipt$summary$total <- length(receipt$tests)
receipt$summary$passed <- sum(vapply(receipt$tests, function(x) isTRUE(x$ok), logical(1)))
receipt$summary$failed <- receipt$summary$total - receipt$summary$passed
receipt$summary$failures <- failures
receipt$summary$status <- if (receipt$summary$failed == 0) "PASS" else "FAIL"
receipt$finished_utc <- ts_utc()

json <- jsonlite::toJSON(receipt, auto_unbox=TRUE, pretty=TRUE, null="null", na="string")
writeLines(json, receipt_path)
cat(json, "\n")
if (receipt$summary$failed > 0) quit(status=1)
