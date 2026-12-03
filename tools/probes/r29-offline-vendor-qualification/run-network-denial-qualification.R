#!/usr/bin/env Rscript
# R29 network-denied source-package installation qualification (disposable fixture).
# Extends r29-offline-vendor-qualification: Cargo-offline mode is necessary but not
# sufficient here; this run proves installation from a fresh source-package extraction
# under actual OS-level network denial with an attempted-network control.
# Not a production FH wrapper. No production binding scaffold/cutover. G1 remains gated.

ts_utc <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
`%||%` <- function(a,b) if (is.null(a) || length(a)==0 || (is.character(a)&&all(!nzchar(a)))) b else a

args <- commandArgs(trailingOnly = FALSE)
file_arg <- grep("^--file=", args, value = TRUE)
script_dir <- if (length(file_arg)) dirname(normalizePath(sub("^--file=", "", file_arg[1]))) else normalizePath(getwd())
probe_pkg <- file.path(script_dir, "probe-pkg")
out_dir <- file.path(script_dir, "out-network-denial")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
receipt_path <- file.path(script_dir, "receipt-network-denial.json")

rust_toolchain <- "1.85.0"
cargo <- function(...) system2("cargo", c(paste0("+", rust_toolchain), ...), stdout = TRUE, stderr = TRUE)

sha256_file <- function(path) {
  if (!file.exists(path)) return(NA_character_)
  out <- system2("shasum", c("-a","256", path), stdout = TRUE, stderr = TRUE)
  sub(" .*", "", out[1])
}

portable_path <- function(p) {
  if (is.null(p) || length(p)==0 || is.na(p)) return(p)
  p <- normalizePath(p, mustWork = FALSE)
  sd <- normalizePath(script_dir, mustWork = FALSE)
  prefix <- paste0(sd, "/")
  if (startsWith(p, prefix)) paste0("<probe>/", substring(p, nchar(prefix)+1L)) else p
}

receipt <- list(
  probe = "r29-network-denial-source-install-qualification",
  extends = "r29-offline-vendor-qualification",
  issue = "FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#29",
  timestamp_utc = ts_utc(),
  g1_note = "G1 remains gated; this is bounded preparation/qualification evidence only. No production wrapper/cutover, no CRAN readiness, no broad platform support claim.",
  scope_note = "Disposable extendr packaging-mechanism fixture. Successful run is packaging-mechanism evidence, not production-wrapper, CRAN, or broad platform acceptance.",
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
  "source_package_built",
  "source_package_contains_lock",
  "source_package_contains_vendor_tarball",
  "network_denial_attempted_network_fails",
  "network_denial_install",
  "network_denial_install_used_packaged_archive",
  "network_denial_install_used_offline_flags",
  "network_denial_install_no_inherited_target_cache",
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

# --- Network denial helper ---
netns_mode <- "none"
detect_netns_mode <- function() {
  if (Sys.info()[["sysname"]] != "Linux") return("none")
  st <- suppressWarnings(system2("unshare", c("--user","--net","--map-root-user","--","true"), stdout=FALSE, stderr=FALSE))
  if (isTRUE(st == 0)) return("userns")
  # fallback: sudo unshare --net (needs CAP_SYS_ADMIN; brings lo up; runs cmd as original user)
  st2 <- suppressWarnings(system2("sudo", c("-n","unshare","--net","--","true"), stdout=FALSE, stderr=FALSE))
  if (isTRUE(st2 == 0)) return("sudo-netns")
  "none"
}
can_unshare_net <- function() detect_netns_mode() != "none"

run_in_netns <- function(cmd, args, stdout=NULL, stderr=NULL, env=character()) {
  mode <- if (netns_mode == "none") detect_netns_mode() else netns_mode
  if (mode == "userns") {
    ns_args <- c("--user","--net","--map-root-user","--", cmd, args)
    runner <- "unshare"
  } else if (mode == "sudo-netns") {
    # bring up loopback as root, then drop to original user
    uid <- trimws(system2("id", "-u", stdout=TRUE)[1])
    gid <- trimws(system2("id", "-g", stdout=TRUE)[1])
    env_str <- paste(shQuote(env), collapse=" ")
    cmd_str <- paste(shQuote(c(cmd, args)), collapse=" ")
    inner <- paste0(
      "ip link set lo up 2>/dev/null || true; ",
      "exec setpriv --reuid=", uid, " --regid=", gid, " --keep-groups -- env ",
      env_str, " ", cmd_str
    )
    ns_args <- c("-n", "unshare", "--net", "--", "sh", "-c", inner)
    runner <- "sudo"
  } else {
    return(list(status=127L, out="network denial not available"))
  }
  shell_env <- vapply(env, function(entry) {
    equal <- regexpr("=", entry, fixed=TRUE)[1]
    stopifnot(equal > 1L)
    paste0(substr(entry, 1L, equal), shQuote(substring(entry, equal + 1L)))
  }, character(1), USE.NAMES=FALSE)
  if (!is.null(stdout) || !is.null(stderr)) {
    st <- system2(runner, shQuote(ns_args), stdout=stdout %||% "", stderr=stderr %||% "", env=shell_env)
    return(list(status=st))
  }
  out <- system2(runner, shQuote(ns_args), stdout=TRUE, stderr=TRUE, env=shell_env)
  list(status=attr(out,"status") %||% 0L, out=out)
}

# --- Phase 1: Online preparation / vendoring / lock preservation ---
rust_src <- file.path(probe_pkg, "src", "rust")
vendor_dir <- file.path(rust_src, "vendor")
vendor_tar <- file.path(rust_src, "vendor.tar.xz")
vendor_cfg <- file.path(rust_src, "vendor-config.toml")
lock_file <- file.path(rust_src, "Cargo.lock")
vendor_log <- file.path(out_dir, "vendor.log")
tar_log <- file.path(out_dir, "vendor-tar.log")
tree_file <- file.path(out_dir, "cargo-tree.txt")

phase_vendor <- list(name="vendor-online-prep", network_allowed=TRUE)
committed_lock_sha <- NA_character_
if (file.exists(lock_file)) committed_lock_sha <- sha256_file(lock_file)
phase_vendor$committed_lock_sha256 <- committed_lock_sha

if (!file.exists(lock_file)) {
  add_test("vendor_lock_preserved", FALSE, list(reason="Cargo.lock missing; refusing to regenerate"))
  add_test("vendor_artifacts_present", FALSE, list(reason="lock missing"))
  add_test("cargo_lock_present", FALSE, list(reason="lock missing"))
} else {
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
  tree_cargo_home <- file.path(out_dir, "cargo-home-tree")
  dir.create(tree_cargo_home, recursive=TRUE, showWarnings=FALSE)
  writeLines(c("[source.crates-io]", 'replace-with = "vendored-sources"', "", "[source.vendored-sources]", paste0('directory = "', normalizePath(vendor_dir), '"')), file.path(tree_cargo_home, "config.toml"))
  tree_out <- system2("cargo", c(paste0("+",rust_toolchain),"tree","--locked","--offline","--manifest-path",file.path(rust_src,"Cargo.toml"),"-e","normal","--prefix","depth"), stdout=tree_file, stderr=TRUE, env=c(paste0("CARGO_HOME=", tree_cargo_home), "CARGO_NET_OFFLINE=true", paste0("PATH=", Sys.getenv("PATH"))))
  phase_vendor$cargo_tree_status <- attr(tree_out,"status") %||% 0L
  phase_vendor$cargo_tree_offline <- TRUE
  add_test("vendor_artifacts_present", (isTRUE(skip_vendor) || vendor_out == 0) && tar_status == 0 && file.exists(vendor_tar), list(skipped=skip_vendor, bytes=phase_vendor$vendor_tar_bytes, sha256=phase_vendor$vendor_tar_sha256))
  add_test("cargo_lock_present", file.exists(lock_file), list(sha256=post_lock_sha))
}
receipt$phases$vendor <- phase_vendor

# --- Phase 2: Construct exact source-package candidate ---
phase_srcpkg <- list(name="source-package-candidate", network_allowed=TRUE)
build_dir <- file.path(out_dir, "srcpkg-build")
unlink(build_dir, recursive=TRUE)
dir.create(build_dir, recursive=TRUE, showWarnings=FALSE)
# stage a clean copy of probe package for R CMD build
stage_pkg <- file.path(build_dir, "probe-pkg")
dir.create(stage_pkg, recursive=TRUE, showWarnings=FALSE)
# copy probe_pkg contents, excluding build caches
src_files <- list.files(probe_pkg, all.files=TRUE, no..=TRUE, full.names=TRUE)
file.copy(src_files, stage_pkg, recursive=TRUE)
# clean staged caches but keep rust/vendor and vendor.tar.xz and Cargo.lock
unlink(file.path(stage_pkg, "src", "rust", "target"), recursive=TRUE)
unlink(file.path(stage_pkg, "src", ".cargo"), recursive=TRUE)
unlink(file.path(stage_pkg, "src", "vendor"), recursive=TRUE)
unlink(file.path(stage_pkg, "src", "*.o"))
unlink(file.path(stage_pkg, "src", "*.so"))
# ensure vendor.tar.xz and Cargo.lock exist in staged copy
staged_lock <- file.path(stage_pkg, "src", "rust", "Cargo.lock")
staged_tar <- file.path(stage_pkg, "src", "rust", "vendor.tar.xz")
phase_srcpkg$staged_lock_sha256 <- sha256_file(staged_lock)
phase_srcpkg$staged_vendor_tar_sha256 <- sha256_file(staged_tar)

build_log <- file.path(out_dir, "r-cmd-build.log")
# R CMD build writes tarball in cwd
old_wd <- getwd()
setwd(build_dir)
build_status <- system2("R", c("CMD","build","probe-pkg"), stdout=build_log, stderr=build_log)
setwd(old_wd)
phase_srcpkg$build_status <- build_status
phase_srcpkg$build_log <- portable_path(build_log)
tarballs <- list.files(build_dir, pattern="^r28extendrprobe_.*\\.tar\\.gz$", full.names=TRUE)
src_tarball <- if (length(tarballs)>0) tarballs[order(tarballs)][length(tarballs)] else NA_character_
phase_srcpkg$source_tarball <- portable_path(src_tarball)
phase_srcpkg$source_tarball_sha256 <- if (!is.na(src_tarball) && file.exists(src_tarball)) sha256_file(src_tarball) else NA_character_
add_test("source_package_built", build_status == 0 && !is.na(src_tarball) && file.exists(src_tarball), list(status=build_status, tarball=portable_path(src_tarball), sha256=phase_srcpkg$source_tarball_sha256))

# verify tarball contains lock and vendor.tar.xz
tar_listing <- character()
if (!is.na(src_tarball) && file.exists(src_tarball)) {
  tar_listing <- system2("tar", c("-tzf", src_tarball), stdout=TRUE, stderr=TRUE)
}
has_lock <- any(grepl("src/rust/Cargo\\.lock$", tar_listing))
has_vendor_tar <- any(grepl("src/rust/vendor\\.tar\\.xz$", tar_listing))
phase_srcpkg$tar_has_lock <- has_lock
phase_srcpkg$tar_has_vendor_tarball <- has_vendor_tar
add_test("source_package_contains_lock", has_lock, list(listing_count=length(tar_listing)))
add_test("source_package_contains_vendor_tarball", has_vendor_tar, list(listing_count=length(tar_listing)))
receipt$phases$source_package <- phase_srcpkg

# --- Phase 3: Network-denied install from fresh extraction ---
phase_nd <- list(name="network-denied-install")
netns_mode <<- detect_netns_mode()
nd_available <- netns_mode != "none"
phase_nd$network_denial_available <- nd_available
phase_nd$network_denial_mode <- netns_mode
phase_nd$network_denial_mechanism <- if (nd_available) {
  if (netns_mode=="userns") "unshare --user --net --map-root-user (Linux user+net namespace; loopback only, no external network)"
  else "sudo unshare --net (Linux network namespace as root; loopback up; commands executed as original user; no external network)"
} else "NOT_RUN: no usable Linux network-denial namespace (unshare -Urn and sudo unshare -n unavailable/denied)"
receipt$phases$network_denial <- phase_nd

nd_log <- file.path(out_dir, "install-network-denied.log")
nd_lib <- file.path(out_dir, "r-lib-network-denied")
unlink(nd_lib, recursive=TRUE)
dir.create(nd_lib, recursive=TRUE, showWarnings=FALSE)
nd_extract_dir <- file.path(out_dir, "extract-network-denied")
unlink(nd_extract_dir, recursive=TRUE)
dir.create(nd_extract_dir, recursive=TRUE, showWarnings=FALSE)

install_status <- 1L
install_log_txt <- ""
archive_used <- FALSE
pre_install_caches_cleaned <- FALSE

if (!nd_available) {
  reason <- phase_nd$network_denial_mechanism
  add_test("network_denial_attempted_network_fails", FALSE, list(reason=reason))
  add_test("network_denial_install", FALSE, list(reason=reason))
  add_test("network_denial_install_used_packaged_archive", FALSE, list(reason=reason))
  add_test("network_denial_install_used_offline_flags", FALSE, list(reason=reason))
  add_test("network_denial_install_no_inherited_target_cache", FALSE, list(reason=reason))
} else if (is.na(src_tarball) || !file.exists(src_tarball)) {
  add_test("network_denial_attempted_network_fails", FALSE, list(reason="source tarball missing"))
  add_test("network_denial_install", FALSE, list(reason="source tarball missing"))
  add_test("network_denial_install_used_packaged_archive", FALSE, list(reason="source tarball missing"))
  add_test("network_denial_install_used_offline_flags", FALSE, list(reason="source tarball missing"))
  add_test("network_denial_install_no_inherited_target_cache", FALSE, list(reason="source tarball missing"))
} else {
  # 3a. Attempted-network control inside same netns mechanism
  # Use Rscript socketConnection to external IP; in denied netns it must fail.
  ctrl_cmd <- "Rscript"
  ctrl_script <- file.path(out_dir, "network-control.R")
  writeLines(c(
    'cat("NETWORK_ATTEMPT\\n")',
    'cat("NETWORK_NAMESPACE=", Sys.readlink("/proc/self/ns/net"), "\\n", sep="")',
    'quit(status=tryCatch({con<-socketConnection("93.184.216.34",80,timeout=2);close(con);1L},error=function(e){cat("NETWORK_DENIED\\n");0L}))'
  ), ctrl_script)
  ctrl_args <- ctrl_script
  ctrl <- run_in_netns(ctrl_cmd, ctrl_args)
  ctrl_text <- paste(ctrl$out, collapse="\n")
  ns_line <- grep("^NETWORK_NAMESPACE=", ctrl$out, value=TRUE)
  parent_ns <- Sys.readlink("/proc/self/ns/net")
  separate_ns <- length(ns_line) == 1L && !is.na(parent_ns) && nzchar(parent_ns) &&
    !identical(sub("^NETWORK_NAMESPACE=", "", ns_line), parent_ns)
  ctrl_ok <- identical(ctrl$status, 0L) && separate_ns &&
    any(ctrl$out == "NETWORK_ATTEMPT") && any(ctrl$out == "NETWORK_DENIED")
  phase_nd$network_control <- list(command=paste(ctrl_cmd, ctrl_script), status=ctrl$status,
    output=ctrl_text, separate_network_namespace=separate_ns,
    expected="executed socket attempt and denial in a distinct network namespace")
  add_test("network_denial_attempted_network_fails", ctrl_ok, phase_nd$network_control)

  # 3b. Fresh extraction
  xt_status <- system2("tar", c("-xzf", src_tarball, "-C", nd_extract_dir), stdout=TRUE, stderr=TRUE)
  extracted <- list.dirs(nd_extract_dir, recursive=FALSE, full.names=TRUE)
  extracted_pkg <- if (length(extracted)==1) extracted[1] else NA_character_
  phase_nd$extracted_pkg <- portable_path(extracted_pkg)
  phase_nd$extract_status <- attr(xt_status, "status") %||% 0L

  # 3c. Clean build state in extraction
  if (!is.na(extracted_pkg)) {
    unlink(file.path(extracted_pkg, "src", "rust", "target"), recursive=TRUE)
    unlink(file.path(extracted_pkg, "src", ".cargo"), recursive=TRUE)
    unlink(file.path(extracted_pkg, "src", "vendor"), recursive=TRUE)
    unlink(file.path(extracted_pkg, "src", "*.o"))
    unlink(file.path(extracted_pkg, "src", "*.so"))
    pre_install_caches_cleaned <- !dir.exists(file.path(extracted_pkg, "src", "rust", "target")) &&
      !dir.exists(file.path(extracted_pkg, "src", ".cargo")) &&
      !dir.exists(file.path(extracted_pkg, "src", "vendor"))
  }
  phase_nd$pre_install_caches_cleaned <- pre_install_caches_cleaned

  # 3d. Install in network-denied environment with clean CARGO_HOME
  nd_cargo_home <- file.path(out_dir, "cargo-home-network-denied")
  unlink(nd_cargo_home, recursive=TRUE)
  dir.create(nd_cargo_home, recursive=TRUE, showWarnings=FALSE)
  install_env <- c(
    "CARGO_NET_OFFLINE=true",
    paste0("CARGO_HOME=", nd_cargo_home),
    paste0("PATH=", Sys.getenv("PATH")),
    paste0("HOME=", Sys.getenv("HOME")),
    paste0("R_LIBS_USER=", nd_lib)
  )
  install_args <- c("CMD","INSTALL","--no-test-load", paste0("--library=", nd_lib), extracted_pkg)
  inst <- run_in_netns("R", install_args, stdout=nd_log, stderr=nd_log, env=install_env)
  install_status <- inst$status
  install_log_txt <- if (file.exists(nd_log)) paste(readLines(nd_log, warn=FALSE), collapse="\n") else ""
  archive_used <- grepl("Using offline vendor tarball (packaged archive)", install_log_txt, fixed=TRUE)
  phase_nd$install_status <- install_status
  phase_nd$install_log <- portable_path(nd_log)
  phase_nd$lib <- portable_path(nd_lib)
  phase_nd$cargo_home <- portable_path(nd_cargo_home)
  phase_nd$archive_used <- archive_used

  add_test("network_denial_install", install_status == 0, list(status=install_status, log=portable_path(nd_log)))
  add_test("network_denial_install_used_packaged_archive", archive_used, list(evidence="install log must contain packaged archive marker"))
  add_test("network_denial_install_used_offline_flags", grepl("--offline --locked", install_log_txt, fixed=TRUE) && grepl("CARGO_NET_OFFLINE=true", install_log_txt, fixed=TRUE), list(evidence="install log contains offline flags"))
  add_test("network_denial_install_no_inherited_target_cache", isTRUE(pre_install_caches_cleaned) && grepl("Clean build: removed target/cargo/vendor", install_log_txt, fixed=TRUE), list(pre_install_caches_cleaned=pre_install_caches_cleaned))
}
receipt$phases$network_denial <- phase_nd

# --- Phase 4: R-native checks on installed package (network-denied install) ---
phase_r <- list(name="r-native-installed-network-denied")
r_check_names <- c("raw_echo","raw_with_nul","raw_nul_count","raw_non_utf8","raw_roundtrip_structured","structured_ok","structured_err_result","error_conversion_is_error","cleanup_success","cleanup_error_drop","panic_converted_to_r_error","boundary_2pow53_minus_1_within","boundary_2pow53_exceeds","boundary_string_within","boundary_string_exceeds_lossless","boundary_string_i64_min")
if (install_status != 0) {
  phase_r$skipped <- TRUE
  phase_r$reason <- "network-denied install failed; required R-native checks recorded as failures"
  for (nm in r_check_names) add_test(nm, FALSE, list(reason="install failed"))
} else {
  .libPaths(c(nd_lib, .libPaths()))
  ns_load_ok <- tryCatch({ library(r28extendrprobe); TRUE }, error=function(e) { phase_r$load_error <<- conditionMessage(e); FALSE })
  phase_r$loaded <- ns_load_ok
  if (!ns_load_ok) {
    for (nm in r_check_names) add_test(nm, FALSE, list(reason="package load failed"))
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

# --- Phase 5: Negative controls (missing/corrupt archive) ---
phase_neg <- list(name="negative-controls")
nd_env <- c("CARGO_NET_OFFLINE=true", paste0("PATH=", Sys.getenv("PATH")), paste0("HOME=", Sys.getenv("HOME")))

run_install_cmd <- function(args, stdout, stderr, env) {
  if (nd_available) {
    run_in_netns("R", args, stdout=stdout, stderr=stderr, env=env)
  } else {
    st <- system2("R", args, stdout=stdout, stderr=stderr, env=env)
    list(status=st)
  }
}

# 5a. missing archive fails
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
neg_res <- run_install_cmd(c("CMD","INSTALL","--no-test-load", paste0("--library=", file.path(neg_dir,"lib")), neg_pkg), neg_log, neg_log, nd_env)
neg_status <- neg_res$status
neg_txt <- if (file.exists(neg_log)) paste(readLines(neg_log, warn=FALSE), collapse="\n") else ""
saw_missing <- grepl("no rust/vendor.tar.xz", neg_txt, fixed=TRUE)
add_test("negative_control_missing_archive_fails", neg_status != 0 && saw_missing, list(status=neg_status, saw_error=saw_missing, network_denied=nd_available))

# 5b. corrupt archive fails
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
neg2_res <- run_install_cmd(c("CMD","INSTALL","--no-test-load", paste0("--library=", file.path(neg2_dir,"lib")), neg2_pkg), neg2_log, neg2_log, nd_env)
neg2_status <- neg2_res$status
neg2_txt <- if (file.exists(neg2_log)) paste(readLines(neg2_log, warn=FALSE), collapse="\n") else ""
saw_corrupt <- grepl("ERROR: cannot extract rust/vendor.tar.xz", neg2_txt, fixed=TRUE)
add_test("negative_control_corrupt_archive_fails", neg2_status != 0 && saw_corrupt, list(status=neg2_status, saw_error=saw_corrupt, network_denied=nd_available))

# 5c. summary fail-closed
s0 <- evaluate_summary(list(), REQUIRED_TESTS)
s1 <- evaluate_summary(list(list(name=REQUIRED_TESTS[1], ok=TRUE)), REQUIRED_TESTS)
sdup <- evaluate_summary(list(list(name="a",ok=TRUE), list(name="a",ok=TRUE)), c("a"))
smiss <- evaluate_summary(lapply(REQUIRED_TESTS[REQUIRED_TESTS != "raw_echo"], function(n) list(name=n, ok=TRUE)), REQUIRED_TESTS)
sfail <- evaluate_summary(lapply(REQUIRED_TESTS, function(n) list(name=n, ok=!identical(n,"raw_echo"))), REQUIRED_TESTS)
fail_closed_ok <- identical(s0$status,"FAIL") && identical(s1$status,"FAIL") && identical(sdup$status,"FAIL") && identical(smiss$status,"FAIL") && identical(sfail$status,"FAIL")
add_test("negative_control_receipt_summary_fail_closed", fail_closed_ok, list(zero=s0$status, single=s1$status, dup=sdup$status, missing=smiss$status, one_failure=sfail$status))
receipt$phases$negative_controls <- phase_neg

# --- Summary / portability / receipt ---
receipt$archive_reproducibility <- list(
  vendor_tarball_sha256 = phase_vendor$vendor_tar_sha256 %||% NA_character_,
  cargo_lock_sha256 = phase_vendor$cargo_lock_sha256 %||% NA_character_,
  reproducible = "NOT_CLAIMED",
  note = "cargo-vendor output and tarball bytes may be environment-sensitive (timestamps/tooling). No independent regeneration equality demonstrated in this run; do not claim deterministic archives without independent regeneration equality evidence."
)
receipt$portability_note <- "Absolute paths sanitized where practical via <probe> prefix; receipt records platform/tool identities for reproducibility context."

summary <- evaluate_summary(receipt$tests, REQUIRED_TESTS)
summary$required_count <- length(REQUIRED_TESTS)
summary$required_tests <- REQUIRED_TESTS
receipt$summary <- summary
receipt$finished_utc <- ts_utc()

json <- jsonlite::toJSON(receipt, auto_unbox = TRUE, pretty = TRUE, null = "null", na = "string")
writeLines(json, receipt_path)
cat(json)
cat("\n")
if (!identical(summary$status, "PASS")) quit(status = 2) else quit(status = 0)
