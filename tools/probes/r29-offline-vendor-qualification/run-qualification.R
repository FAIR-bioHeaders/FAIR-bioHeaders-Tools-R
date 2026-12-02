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

sha256_file <- function(path) {
  if (!file.exists(path)) return(NA_character_)
  out <- system2("shasum", c("-a","256", path), stdout = TRUE, stderr = TRUE)
  sub(" .*", "", out[1])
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
test_names_seen <- character()
add_test <- function(name, ok, detail=list()) {
  if (!is.character(name) || length(name)!=1 || !nzchar(name)) stop("invalid test name")
  if (name %in% test_names_seen) {
    # record duplicate as a failing control; do not silently overwrite
    receipt$tests[[length(receipt$tests)+1]] <<- c(list(name=name, ok=FALSE, duplicate=TRUE), detail)
    failures[[length(failures)+1]] <<- name
    return(invisible(FALSE))
  }
  test_names_seen <<- c(test_names_seen, name)
  receipt$tests[[length(receipt$tests)+1]] <<- c(list(name=name, ok=isTRUE(ok)), detail)
  if (!isTRUE(ok)) failures[[length(failures)+1]] <<- name
  invisible(isTRUE(ok))
}

REQUIRED_TESTS <- c(
  "vendor_lock_preserved",
  "vendor_artifacts_present",
  "cargo_lock_present",
  "offline_install",
  "offline_install_used_packaged_archive",
  "offline_install_used_offline_flags",
  "offline_install_no_inherited_target_cache",
  "raw_echo",
  "raw_with_nul",
  "raw_nul_count",
  "raw_non_utf8",
  "raw_roundtrip_structured",
  "structured_ok",
  "structured_err_result",
  "error_conversion_is_error",
  "cleanup_success",
  "cleanup_error_drop",
  "panic_converted_to_r_error",
  "boundary_2pow53_minus_1_within",
  "boundary_2pow53_exceeds",
  "boundary_string_within",
  "boundary_string_exceeds_lossless",
  "boundary_string_i64_min",
  "negative_control_missing_archive_fails",
  "negative_control_corrupt_archive_fails",
  "negative_control_receipt_summary_fail_closed"
)

evaluate_summary <- function(tests, required) {
  names <- vapply(tests, function(x) as.character(x$name %||% ""), character(1))
  oks <- vapply(tests, function(x) isTRUE(x$ok), logical(1))
  dup <- anyDuplicated(names)
  missing_required <- setdiff(required, names)
  has_all_required <- length(missing_required) == 0
  has_duplicates <- dup > 0
  no_missing_cases <- length(tests) > 0
  all_ok <- all(oks)
  counts_ok <- length(tests) == length(names)
  status <- if (no_missing_cases && has_all_required && !has_duplicates && all_ok && counts_ok) "PASS" else "FAIL"
  list(status=status, total=length(tests), passed=sum(oks), failed=sum(!oks),
       missing_required=missing_required, has_duplicates=has_duplicates, duplicate_name=if(has_duplicates) names[dup] else NA_character_)
}

# --- Phase 1: Vendoring / lock preservation ---
rust_src <- file.path(probe_pkg, "src", "rust")
vendor_dir <- file.path(rust_src, "vendor")
vendor_tar <- file.path(rust_src, "vendor.tar.xz")
vendor_cfg <- file.path(rust_src, "vendor-config.toml")
lock_file <- file.path(rust_src, "Cargo.lock")
vendor_log <- file.path(out_dir, "vendor.log")
tar_log <- file.path(out_dir, "vendor-tar.log")
tree_file <- file.path(out_dir, "cargo-tree.txt")

phase_vendor <- list(name="vendor", network_allowed=TRUE)
committed_lock_sha <- NA_character_
if (file.exists(lock_file)) committed_lock_sha <- sha256_file(lock_file)
phase_vendor$committed_lock_sha256 <- committed_lock_sha

# Never regenerate lockfile. Require existing lockfile.
if (!file.exists(lock_file)) {
  add_test("vendor_lock_preserved", FALSE, list(reason="Cargo.lock missing; refusing to regenerate"))
  add_test("vendor_artifacts_present", FALSE, list(reason="lock missing"))
  add_test("cargo_lock_present", FALSE, list(reason="lock missing"))
} else {
  # vendor if needed, but preserve lock
  skip_vendor <- file.exists(vendor_tar) && dir.exists(vendor_dir)
  if (!skip_vendor) {
    unlink(vendor_dir, recursive=TRUE)
    vendor_out <- system2("cargo", c(paste0("+",rust_toolchain),"vendor","--locked","--manifest-path",file.path(rust_src,"Cargo.toml"), vendor_dir),
                          stdout=vendor_log, stderr=vendor_log)
    phase_vendor$vendor_status <- vendor_out
    writeLines(c("[source.crates-io]", 'replace-with = "vendored-sources"', "", "[source.vendored-sources]", 'directory = "vendor"'), vendor_cfg)
    tar_status <- system2("tar", c("-C", rust_src, "-cJf", vendor_tar, "vendor"), stdout=tar_log, stderr=tar_log)
    phase_vendor$tar_status <- tar_status
  } else {
    phase_vendor$skipped <- TRUE
    phase_vendor$reason <- "vendor.tar.xz and vendor dir already present; reuse idempotently"
    vendor_out <- 0L
    tar_status <- 0L
  }
  post_lock_sha <- sha256_file(lock_file)
  phase_vendor$post_lock_sha256 <- post_lock_sha
  lock_preserved <- identical(committed_lock_sha, post_lock_sha)
  add_test("vendor_lock_preserved", lock_preserved, list(committed=committed_lock_sha, post=post_lock_sha))
  phase_vendor$vendor_tar_bytes <- if (file.exists(vendor_tar)) file.info(vendor_tar)$size else NA_real_
  phase_vendor$vendor_tar_sha256 <- sha256_file(vendor_tar)
  phase_vendor$cargo_lock_sha256 <- post_lock_sha
  # cargo tree using vendored config in clean temp CARGO_HOME
  tree_cargo_home <- file.path(out_dir, "cargo-home-tree")
  dir.create(tree_cargo_home, recursive=TRUE, showWarnings=FALSE)
  writeLines(c("[source.crates-io]", 'replace-with = "vendored-sources"', "", "[source.vendored-sources]", paste0('directory = "', normalizePath(vendor_dir), '"')), file.path(tree_cargo_home, "config.toml"))
  tree_out <- system2("cargo", c(paste0("+",rust_toolchain),"tree","--locked","--offline","--manifest-path",file.path(rust_src,"Cargo.toml"),"-e","normal","--prefix","depth"), stdout=tree_file, stderr=TRUE, env=c(paste0("CARGO_HOME=", tree_cargo_home), "CARGO_NET_OFFLINE=true", paste0("PATH=", Sys.getenv("PATH"))))
  phase_vendor$cargo_tree_status <- attr(tree_out,"status") %||% 0L
  phase_vendor$cargo_tree_offline <- TRUE
  phase_vendor$cargo_tree_cargo_home <- tree_cargo_home
  add_test("vendor_artifacts_present", (isTRUE(skip_vendor) || vendor_out == 0) && tar_status == 0 && file.exists(vendor_tar), list(skipped=skip_vendor, bytes=phase_vendor$vendor_tar_bytes, sha256=phase_vendor$vendor_tar_sha256))
  add_test("cargo_lock_present", file.exists(lock_file), list(sha256=post_lock_sha))
}
receipt$phases$vendor <- phase_vendor

# --- Phase 2: Offline build/install (Cargo offline mode) ---
offline_log <- file.path(out_dir, "install-offline.log")
lib_dir <- file.path(out_dir, "r-lib")
unlink(lib_dir, recursive = TRUE)
dir.create(lib_dir, recursive = TRUE, showWarnings = FALSE)
unlink(file.path(out_dir, "neg-missing-archive"), recursive=TRUE)
unlink(file.path(out_dir, "neg-corrupt-archive"), recursive=TRUE)

# Clean inherited build caches/state in source probe package before qualification
unlink(file.path(probe_pkg, "src", "r28extendrprobe.so"))
unlink(Sys.glob(file.path(probe_pkg, "src", "*.o")))
unlink(file.path(probe_pkg, "src", "rust", "target"), recursive = TRUE)
unlink(file.path(probe_pkg, "src", ".cargo"), recursive = TRUE)
unlink(file.path(probe_pkg, "src", "vendor"), recursive = TRUE)
# Keep src/rust/vendor (vendored source deps) - Makevars prefers vendor.tar.xz
pre_install_caches_cleaned <- !dir.exists(file.path(probe_pkg, "src", "rust", "target")) &&
  !dir.exists(file.path(probe_pkg, "src", ".cargo")) &&
  !dir.exists(file.path(probe_pkg, "src", "vendor"))

install_env <- c("CARGO_NET_OFFLINE=true", paste0("PATH=", Sys.getenv("PATH")))
install_args <- c("CMD","INSTALL","--no-test-load", paste0("--library=", lib_dir), probe_pkg)
install_status <- system2("R", install_args, stdout=offline_log, stderr=offline_log, env=install_env)
install_log_txt <- if (file.exists(offline_log)) paste(readLines(offline_log, warn=FALSE), collapse="\n") else ""
archive_used <- grepl("Using offline vendor tarball (packaged archive)", install_log_txt, fixed=TRUE)
no_inherited_target <- !grepl("Fresh", install_log_txt) # weak; primary control is explicit cleanup above
# stronger: ensure rust/target did not exist before and was created only in temp build; we cleaned source.
phase_offline <- list(name="offline-install",
  cargo_offline_enforced="CARGO_NET_OFFLINE=true + cargo --offline --locked in Makevars; clean CARGOTMP/TARGET_DIR/VENDOR_DIR per build",
  os_network_isolation="NOT_RUN - Cargo offline mode does not prove OS-level network isolation; no OS network-denial control executed",
  install_status=install_status, log=offline_log, lib=lib_dir,
  archive_used=archive_used, pre_install_caches_cleaned=pre_install_caches_cleaned)
add_test("offline_install", install_status == 0, list(status=install_status))
add_test("offline_install_used_packaged_archive", archive_used, list(evidence="install log must contain packaged archive marker"))
add_test("offline_install_used_offline_flags", grepl("--offline --locked", install_log_txt, fixed=TRUE) && grepl("CARGO_NET_OFFLINE=true", install_log_txt, fixed=TRUE), list(evidence="install log contains offline flags"))
add_test("offline_install_no_inherited_target_cache", isTRUE(phase_offline$pre_install_caches_cleaned) && grepl("Clean build: removed target/cargo/vendor", install_log_txt, fixed=TRUE), list(pre_install_caches_cleaned=phase_offline$pre_install_caches_cleaned, evidence="script cleared source caches before install and Makevars cleaned build-local target/cargo/vendor at build start"))
receipt$phases$offline_install <- phase_offline

# --- Phase 3: R-native checks on installed package ---
phase_r <- list(name="r-native-installed")
if (install_status != 0) {
  phase_r$skipped <- TRUE
  phase_r$reason <- "install failed; required R-native checks recorded as failures"
  for (nm in c("raw_echo","raw_with_nul","raw_nul_count","raw_non_utf8","raw_roundtrip_structured","structured_ok","structured_err_result","error_conversion_is_error","cleanup_success","cleanup_error_drop","panic_converted_to_r_error","boundary_2pow53_minus_1_within","boundary_2pow53_exceeds","boundary_string_within","boundary_string_exceeds_lossless","boundary_string_i64_min")) {
    add_test(nm, FALSE, list(reason="install failed"))
  }
} else {
  .libPaths(c(lib_dir, .libPaths()))
  ns_load_ok <- tryCatch({ library(r28extendrprobe); TRUE }, error=function(e) { phase_r$load_error <<- conditionMessage(e); FALSE })
  phase_r$loaded <- ns_load_ok
  if (!ns_load_ok) {
    for (nm in c("raw_echo","raw_with_nul","raw_nul_count","raw_non_utf8","raw_roundtrip_structured","structured_ok","structured_err_result","error_conversion_is_error","cleanup_success","cleanup_error_drop","panic_converted_to_r_error","boundary_2pow53_minus_1_within","boundary_2pow53_exceeds","boundary_string_within","boundary_string_exceeds_lossless","boundary_string_i64_min")) {
      add_test(nm, FALSE, list(reason="package load failed"))
    }
  } else {
    b <- as.raw(c(0x01,0x02,0x00,0xff))
    add_test("raw_echo", identical(echo_raw(b), b))
    rn <- raw_with_nul()
    add_test("raw_with_nul", is.raw(rn) && length(rn)==5L && rn[2]==as.raw(0) && rn[4]==as.raw(0))
    add_test("raw_nul_count", count_raw_bytes(rn) == 5L)
    nu <- non_utf8_raw()
    add_test("raw_non_utf8", is.raw(nu) && length(nu)==5L && nu[1]==as.raw(0x80))
    rr <- roundtrip_raw(as.raw(c(0x41,0x00,0x80,0x42)))
    add_test("raw_roundtrip_structured", is.list(rr) && identical(rr$len,4L) && identical(rr$nul_count,1L) && identical(rr$utf8_ok,FALSE) && identical(rr$bytes, as.raw(c(0x41,0x00,0x80,0x42))))
    sok <- structured_ok()
    add_test("structured_ok", is.list(sok) && identical(sok$status,"ok") && identical(sok$code,"PROBE.OK"))
    serr <- structured_err_result()
    add_test("structured_err_result", is.list(serr) && identical(serr$status,"error"))
    err <- tryCatch(fail_with_message("boom-from-rust"), error=function(e) e)
    add_test("error_conversion_is_error", inherits(err,"error"), list(message=conditionMessage(err)))
    p1 <- file.path(out_dir,"cleanup-ok"); p1d <- paste0(p1,".drop"); unlink(c(p1,p1d))
    res1 <- cleanup_probe(p1, FALSE)
    add_test("cleanup_success", is.character(res1) && file.exists(p1d), list(marker=tryCatch(readLines(p1d,warn=FALSE), error=function(e) NA_character_)))
    p2 <- file.path(out_dir,"cleanup-err"); p2d <- paste0(p2,".drop"); unlink(c(p2,p2d))
    err2 <- tryCatch(cleanup_probe(p2, TRUE), error=function(e) e)
    add_test("cleanup_error_drop", inherits(err2,"error") && file.exists(p2d), list(marker=tryCatch(readLines(p2d,warn=FALSE), error=function(e) NA_character_)))
    perr <- tryCatch(panic_probe(), error=function(e) e)
    add_test("panic_converted_to_r_error", inherits(perr,"error"), list(message=conditionMessage(perr)))
    b_ok <- boundary_check_f64(9007199254740991)
    add_test("boundary_2pow53_minus_1_within", isTRUE(b_ok$within_2pow53_minus_1) && !isTRUE(b_ok$exceeds_2pow53_minus_1))
    b_over <- boundary_check_f64(9007199254740992)
    add_test("boundary_2pow53_exceeds", isTRUE(b_over$exceeds_2pow53_minus_1))
    ls_ok <- boundary_roundtrip_i64_string("9007199254740991")
    add_test("boundary_string_within", is.list(ls_ok) && identical(ls_ok$status,"ok") && isTRUE(ls_ok$within_2pow53_minus_1))
    ls_over <- boundary_roundtrip_i64_string("9007199254740992")
    add_test("boundary_string_exceeds_lossless", is.list(ls_over) && identical(ls_over$status,"ok") && isTRUE(ls_over$exceeds_2pow53_minus_1) && identical(ls_over$exact_string,"9007199254740992"))
    ls_min <- boundary_roundtrip_i64_string("-9223372036854775808")
    add_test("boundary_string_i64_min", is.list(ls_min) && identical(ls_min$status,"ok") && isTRUE(ls_min$exceeds_2pow53_minus_1), list(result=ls_min))
  }
}
receipt$phases$r_native <- phase_r

# --- Phase 4: Negative controls (meaningful, executed) ---
phase_neg <- list(name="negative-controls")
neg_dir <- file.path(out_dir, "neg-missing-archive")
dir.create(neg_dir, recursive = TRUE, showWarnings = FALSE)
neg_pkg <- file.path(neg_dir, "probe-pkg")
unlink(neg_pkg, recursive=TRUE)
dir.create(neg_pkg, recursive=TRUE, showWarnings=FALSE)
file.copy(list.files(probe_pkg, full.names=TRUE), neg_pkg, recursive=TRUE)
unlink(file.path(neg_pkg, "src", "rust", "vendor"), recursive=TRUE)
unlink(file.path(neg_pkg, "src", "rust", "vendor.tar.xz"))
unlink(file.path(neg_pkg, "src", "rust", "target"), recursive=TRUE)
unlink(file.path(neg_pkg, "src", ".cargo"), recursive=TRUE)
neg_log <- file.path(out_dir, "neg-missing-archive.log")
dir.create(file.path(neg_dir,"lib"), recursive=TRUE, showWarnings=FALSE)
neg_status <- system2("R", c("CMD","INSTALL","--no-test-load", paste0("--library=", file.path(neg_dir,"lib")), neg_pkg), stdout=neg_log, stderr=neg_log, env=install_env)
neg_txt <- if (file.exists(neg_log)) paste(readLines(neg_log, warn=FALSE), collapse="\n") else ""
add_test("negative_control_missing_archive_fails", neg_status != 0, list(status=neg_status, saw_error=grepl("no rust/vendor.tar.xz", neg_txt, fixed=TRUE)))

neg2_dir <- file.path(out_dir, "neg-corrupt-archive")
dir.create(neg2_dir, recursive = TRUE, showWarnings = FALSE)
neg2_pkg <- file.path(neg2_dir, "probe-pkg")
unlink(neg2_pkg, recursive=TRUE)
dir.create(neg2_pkg, recursive=TRUE, showWarnings=FALSE)
file.copy(list.files(probe_pkg, full.names=TRUE), neg2_pkg, recursive=TRUE)
unlink(file.path(neg2_pkg, "src", "rust", "vendor"), recursive=TRUE)
unlink(file.path(neg2_pkg, "src", "rust", "target"), recursive=TRUE)
unlink(file.path(neg2_pkg, "src", ".cargo"), recursive=TRUE)
writeBin(charToRaw("not-a-valid-xz-archive"), file.path(neg2_pkg, "src", "rust", "vendor.tar.xz"))
neg2_log <- file.path(out_dir, "neg-corrupt-archive.log")
dir.create(file.path(neg2_dir,"lib"), recursive=TRUE, showWarnings=FALSE)
neg2_status <- system2("R", c("CMD","INSTALL","--no-test-load", paste0("--library=", file.path(neg2_dir,"lib")), neg2_pkg), stdout=neg2_log, stderr=neg2_log, env=install_env)
add_test("negative_control_corrupt_archive_fails", neg2_status != 0, list(status=neg2_status))

s0 <- evaluate_summary(list(), REQUIRED_TESTS)
s1 <- evaluate_summary(list(list(name=REQUIRED_TESTS[1], ok=TRUE)), REQUIRED_TESTS)
sdup <- evaluate_summary(list(list(name="a",ok=TRUE), list(name="a",ok=TRUE)), c("a"))
smiss <- evaluate_summary(lapply(REQUIRED_TESTS[REQUIRED_TESTS != "raw_echo"], function(n) list(name=n, ok=TRUE)), REQUIRED_TESTS)
sfail <- evaluate_summary(lapply(REQUIRED_TESTS, function(n) list(name=n, ok=!identical(n,"raw_echo"))), REQUIRED_TESTS)
fail_closed_ok <- identical(s0$status,"FAIL") && identical(s1$status,"FAIL") && identical(sdup$status,"FAIL") && identical(smiss$status,"FAIL") && identical(sfail$status,"FAIL")
add_test("negative_control_receipt_summary_fail_closed", fail_closed_ok, list(zero=s0$status, single=s1$status, dup=sdup$status, missing=smiss$status, one_failure=sfail$status))
receipt$phases$negative_controls <- phase_neg

summary <- evaluate_summary(receipt$tests, REQUIRED_TESTS)
summary$required_count <- length(REQUIRED_TESTS)
summary$required_tests <- REQUIRED_TESTS
receipt$summary <- summary

json <- jsonlite::toJSON(receipt, auto_unbox = TRUE, pretty = TRUE, null = "null", na = "string")
writeLines(json, receipt_path)
cat(json)
cat("\n")
if (!identical(summary$status, "PASS")) quit(status = 2) else quit(status = 0)
