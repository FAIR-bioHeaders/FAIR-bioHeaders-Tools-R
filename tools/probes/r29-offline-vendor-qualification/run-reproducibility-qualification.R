#!/usr/bin/env Rscript
# R29 reproducible-archive qualification (disposable fixture).
# Extends r29-offline-vendor-qualification / run-network-denial-qualification.R:
# demonstrates that TWO independent clean builds from the recorded committed
# inputs produce byte-identical vendor and source archives (documented
# deterministic normalization), then installs the second build's exact source
# archive from fresh extraction under demonstrated OS-level network denial and
# runs the R-native installed-package checks plus artifact-corruption and
# acceptance-accounting controls.
# Not a production FH wrapper. No production binding scaffold/cutover. G1 remains
# gated. No dependency retirement, no CRAN submission/publication.
# Historical receipts (receipt.json, receipt-network-denial.json) are preserved
# unchanged; this script writes receipt-reproducibility.json only.

ts_utc <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
`%||%` <- function(a,b) if (is.null(a) || length(a)==0 || (is.character(a)&&all(!nzchar(a)))) b else a

args <- commandArgs(trailingOnly = FALSE)
file_arg <- grep("^--file=", args, value = TRUE)
script_dir <- if (length(file_arg)) dirname(normalizePath(sub("^--file=", "", file_arg[1]))) else normalizePath(getwd())
probe_pkg <- file.path(script_dir, "probe-pkg")
out_dir <- file.path(script_dir, "out-reproducibility")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
receipt_path <- file.path(script_dir, "receipt-reproducibility.json")

rust_toolchain <- "1.85.0"
epoch0 <- as.POSIXct("1970-01-01 00:00:00", tz = "UTC")
# Deterministic replacement for the R CMD build 'Packaged:' timestamp line.
# R CMD build (R 4.6.2 observed) always stamps current time + user, ignoring any
# pre-set Packaged field and SOURCE_DATE_EPOCH; the qualified source archive is
# therefore the documented deterministic normalization of the raw build output.
PACKAGED_LINE <- "Packaged: 1970-01-01 00:00:00 UTC; r29-reproducible-fixture"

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

# --- deterministic packing helpers (GNU tar + xz -T1 / gzip -n) ---
tar_bin <- NA_character_; tar_version <- NA_character_
for (cand in c("tar", "gtar")) {
  v <- suppressWarnings(system2(cand, "--version", stdout = TRUE, stderr = TRUE))
  if (length(v) && grepl("GNU tar", v[1], fixed = TRUE)) {
    tar_bin <- cand; tar_version <- v[1]; break
  }
}
xz_version <- suppressWarnings(system2("xz", "--version", stdout = TRUE, stderr = TRUE))[1]
gzip_version <- suppressWarnings(system2("gzip", "--version", stdout = TRUE, stderr = TRUE))[1]
pack_tools_ok <- !is.na(tar_bin) && length(xz_version) > 0 && !is.na(xz_version) &&
  length(gzip_version) > 0 && !is.na(gzip_version)

# Two-stage deterministic pack: tar and compression statuses are captured
# SEPARATELY. A single sh pipeline would return only the compressor's status,
# masking a tar failure when gzip/xz succeeds on partial input (Copilot review
# finding on PR #42). Compression is attempted only after tar succeeds.
det_pack <- function(parent_dir, member, out_path, compressor = c("xz", "gzip"), log) {
  compressor <- match.arg(compressor)
  tmp_tar <- paste0(out_path, ".tmp.tar")
  unlink(tmp_tar)
  unlink(out_path)
  tar_cmd <- paste(shQuote(c(tar_bin, "--sort=name", "--mtime=@0", "--owner=0",
                             "--group=0", "--numeric-owner", "--format=gnu",
                             "-C", parent_dir, "-cf", tmp_tar, member)), collapse = " ")
  tar_st <- system2("sh", shQuote(c("-c", paste0(tar_cmd, " 2> ", shQuote(log)))))
  if (!isTRUE(tar_st == 0)) {
    unlink(tmp_tar)
    return(list(status = tar_st, tar_status = tar_st, comp_status = NA_integer_))
  }
  comp_cmd <- if (compressor == "xz") {
    paste(shQuote("xz"), "-T1 -c", shQuote(tmp_tar), ">", shQuote(out_path))
  } else {
    paste(shQuote("gzip"), "-n -c", shQuote(tmp_tar), ">", shQuote(out_path))
  }
  comp_st <- system2("sh", shQuote(c("-c", paste0(comp_cmd, " 2>> ", shQuote(log)))))
  unlink(tmp_tar)
  if (!isTRUE(comp_st == 0)) unlink(out_path)
  list(status = comp_st, tar_status = tar_st, comp_status = comp_st)
}

normalize_mtimes <- function(dir) {
  paths <- c(list.dirs(dir, recursive = TRUE, full.names = TRUE),
             list.files(dir, recursive = TRUE, all.files = TRUE, no.. = TRUE, full.names = TRUE))
  for (p in paths) Sys.setFileTime(p, epoch0)
  invisible(TRUE)
}

file_manifest <- function(dir) {
  files <- sort(list.files(dir, recursive = TRUE, all.files = TRUE, no.. = TRUE, full.names = FALSE))
  if (!length(files)) return(list(files = character(), sha256 = character(), lines = character(), digest = NA_character_, count = 0L))
  out <- system2("shasum", c("-a", "256", file.path(dir, files)), stdout = TRUE, stderr = TRUE)
  shas <- sub(" .*", "", out)
  lines <- paste(files, shas)
  tmp <- tempfile(); writeLines(lines, tmp)
  digest <- sha256_file(tmp); unlink(tmp)
  list(files = files, sha256 = shas, lines = lines, digest = digest, count = length(files))
}

receipt <- list(
  probe = "r29-reproducible-archive-qualification",
  extends = "r29-offline-vendor-qualification",
  issue = "FAIR-bioHeaders/FAIR-bioHeaders-Tools-R#29",
  timestamp_utc = ts_utc(),
  g1_note = "G1 remains gated; this is bounded packaging-mechanism qualification evidence only. No production wrapper/cutover, no dependency retirement, no CRAN readiness/submission, no broad platform support claim.",
  scope_note = "Disposable extendr packaging-mechanism fixture. Byte-identity and network-denied install are demonstrated only for the platform/toolchain recorded in this receipt; other platforms are NOT_RUN.",
  environment = list(
    r_version = R.version.string,
    platform = R.version$platform,
    os = Sys.info()[["sysname"]],
    arch = Sys.info()[["machine"]],
    rust_toolchain = rust_toolchain,
    cargo_version = system2("cargo", c(paste0("+", rust_toolchain), "--version"), stdout=TRUE, stderr=TRUE),
    rustc_version = system2("rustc", c(paste0("+", rust_toolchain), "--version"), stdout=TRUE, stderr=TRUE),
    tar_version = tar_version %||% "NOT_AVAILABLE",
    xz_version = xz_version %||% "NOT_AVAILABLE",
    gzip_version = gzip_version %||% "NOT_AVAILABLE"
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

r_check_names <- c("raw_echo","raw_with_nul","raw_nul_count","raw_non_utf8","raw_roundtrip_structured","structured_ok","structured_err_result","error_conversion_is_error","cleanup_success","cleanup_error_drop","panic_converted_to_r_error","boundary_2pow53_minus_1_within","boundary_2pow53_exceeds","boundary_string_within","boundary_string_exceeds_lossless","boundary_string_i64_min")

REQUIRED_TESTS <- c(
  "inputs_recorded",
  "deterministic_pack_tools_available",
  "vendor_build_1_ok",
  "vendor_build_2_ok",
  "vendor_lock_preserved",
  "vendor_content_manifests_identical",
  "vendor_archives_byte_identical",
  "source_build_1_ok",
  "source_build_2_ok",
  "source_archives_byte_identical",
  "network_denial_attempted_network_fails",
  "network_denial_install",
  "network_denial_install_used_packaged_archive",
  "network_denial_install_used_offline_flags",
  "network_denial_install_no_inherited_target_cache",
  r_check_names,
  "negative_control_missing_archive_fails",
  "negative_control_corrupt_archive_fails",
  "negative_control_tampered_vendor_checksum_fails",
  "negative_control_tampered_source_tarball_detected",
  "negative_control_pack_failure_propagates",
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
  unexpected_names <- setdiff(names, required)
  counts_ok <- length(tests) == length(required) && length(unexpected_names) == 0
  status <- if (no_missing_cases && has_all_required && !has_duplicates && all_ok && counts_ok) "PASS" else "FAIL"
  list(status=status, total=length(tests), passed=sum(oks), failed=sum(!oks),
       missing_required=missing_required, unexpected_names=unexpected_names, counts_ok=counts_ok, has_duplicates=has_duplicates, duplicate_name=if(has_duplicates) names[dup] else NA_character_)
}

# --- Network denial helpers (same corrected transport as the merged fixture) ---
netns_mode <- "none"
detect_netns_mode <- function() {
  if (Sys.info()[["sysname"]] != "Linux") return("none")
  st <- suppressWarnings(system2("unshare", c("--user","--net","--map-root-user","--","true"), stdout=FALSE, stderr=FALSE))
  if (isTRUE(st == 0)) return("userns")
  st2 <- suppressWarnings(system2("sudo", c("-n","unshare","--net","--","true"), stdout=FALSE, stderr=FALSE))
  if (isTRUE(st2 == 0)) return("sudo-netns")
  "none"
}

run_in_netns <- function(cmd, args, stdout=NULL, stderr=NULL, env=character()) {
  mode <- if (netns_mode == "none") detect_netns_mode() else netns_mode
  if (mode == "userns") {
    ns_args <- c("--user","--net","--map-root-user","--", cmd, args)
    runner <- "unshare"
  } else if (mode == "sudo-netns") {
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

# --- Phase 0: record committed inputs ---
phase_inputs <- list(name="recorded-inputs")
lock_file <- file.path(probe_pkg, "src", "rust", "Cargo.lock")
committed_lock_sha <- if (file.exists(lock_file)) sha256_file(lock_file) else NA_character_
probe_manifest <- file_manifest(probe_pkg)
phase_inputs$probe_pkg_manifest_digest <- probe_manifest$digest
phase_inputs$probe_pkg_file_count <- probe_manifest$count
phase_inputs$probe_pkg_manifest <- probe_manifest$lines
phase_inputs$cargo_lock_sha256 <- committed_lock_sha
phase_inputs$committed_vendor_tar_sha256 <- sha256_file(file.path(probe_pkg, "src", "rust", "vendor.tar.xz"))
phase_inputs$note <- "Recorded inputs are the committed probe-pkg tree. Clean builds regenerate vendor.tar.xz from the committed Cargo.lock (the committed vendor archive is excluded from staging and preserved untouched); the source archive is R CMD build output under the documented deterministic normalization."
receipt$phases$inputs <- phase_inputs
add_test("inputs_recorded", probe_manifest$count > 0 && !is.na(committed_lock_sha),
         list(files=probe_manifest$count, manifest_digest=probe_manifest$digest, lock_sha256=committed_lock_sha))
add_test("deterministic_pack_tools_available", pack_tools_ok,
         list(tar=tar_version %||% "NOT_AVAILABLE", xz=xz_version %||% "NOT_AVAILABLE", gzip=gzip_version %||% "NOT_AVAILABLE"))

# --- Phases 1+2: two independent clean builds ---
build_results <- list()
candidate_paths <- c(NA_character_, NA_character_)
vendor_sha <- c(NA_character_, NA_character_)
source_sha <- c(NA_character_, NA_character_)
raw_source_sha <- c(NA_character_, NA_character_)
vendor_manifest_digests <- c(NA_character_, NA_character_)
lock_preserved_all <- TRUE

clean_stage_copy <- function(dest) {
  unlink(dest, recursive=TRUE)
  dir.create(dest, recursive=TRUE, showWarnings=FALSE)
  file.copy(list.files(probe_pkg, all.files=TRUE, no..=TRUE, full.names=TRUE), dest, recursive=TRUE)
  unlink(file.path(dest, "src", "rust", "target"), recursive=TRUE)
  unlink(file.path(dest, "src", ".cargo"), recursive=TRUE)
  unlink(file.path(dest, "src", "vendor"), recursive=TRUE)
  unlink(file.path(dest, "src", "rust", "vendor"), recursive=TRUE)
  unlink(file.path(dest, "src", "rust", "vendor.tar.xz"))
  unlink(file.path(dest, "src", "*.o"))
  unlink(file.path(dest, "src", "*.so"))
}

if (!pack_tools_ok) {
  reason <- "GNU tar / xz / gzip not all available; deterministic regeneration cannot be demonstrated (fail closed)"
  for (nm in c("vendor_build_1_ok","vendor_build_2_ok","vendor_lock_preserved",
               "vendor_content_manifests_identical","vendor_archives_byte_identical",
               "source_build_1_ok","source_build_2_ok","source_archives_byte_identical",
               "negative_control_pack_failure_propagates")) {
    add_test(nm, FALSE, list(reason=reason))
  }
} else {
  for (i in 1:2) {
    bdir <- file.path(out_dir, paste0("build-", i))
    unlink(bdir, recursive=TRUE)
    dir.create(bdir, recursive=TRUE, showWarnings=FALSE)
    b <- list(name=paste0("clean-build-", i), network_allowed_for_vendoring=TRUE)

    # 1. clean rust source staging (no vendor dir/archive, no target, fresh CARGO_HOME)
    rust_work <- file.path(bdir, "rust-src")
    dir.create(rust_work, recursive=TRUE, showWarnings=FALSE)
    rust_src_orig <- file.path(probe_pkg, "src", "rust")
    for (f in c("Cargo.toml","Cargo.lock","build.rs","vendor-config.toml")) {
      file.copy(file.path(rust_src_orig, f), rust_work)
    }
    file.copy(file.path(rust_src_orig, "src"), rust_work, recursive=TRUE)
    cargo_home <- file.path(bdir, "cargo-home")
    dir.create(cargo_home, recursive=TRUE, showWarnings=FALSE)
    b$cargo_home <- portable_path(cargo_home)
    lock_before <- sha256_file(file.path(rust_work, "Cargo.lock"))

    vendor_log <- file.path(bdir, "cargo-vendor.log")
    vst <- system2("cargo", c(paste0("+",rust_toolchain),"vendor","--locked",
                              "--manifest-path",file.path(rust_work,"Cargo.toml"),
                              file.path(rust_work,"vendor")),
                   stdout=vendor_log, stderr=vendor_log,
                   env=c(paste0("CARGO_HOME=",cargo_home), paste0("PATH=",Sys.getenv("PATH")), paste0("HOME=",Sys.getenv("HOME"))))
    b$vendor_status <- vst
    b$vendor_log <- portable_path(vendor_log)
    lock_after <- sha256_file(file.path(rust_work, "Cargo.lock"))
    b$lock_sha256_before <- lock_before
    b$lock_sha256_after <- lock_after
    lock_preserved_all <- lock_preserved_all && identical(lock_before, committed_lock_sha) && identical(lock_after, committed_lock_sha)

    # deterministic vendor pack
    vendor_tar <- file.path(bdir, "vendor.tar.xz")
    pack_log <- file.path(bdir, "vendor-pack.log")
    vp <- det_pack(rust_work, "vendor", vendor_tar, "xz", pack_log)
    pst <- vp$status
    b$vendor_pack_status <- pst
    b$vendor_pack_tar_status <- vp$tar_status
    b$vendor_pack_comp_status <- vp$comp_status
    vendor_sha[i] <- sha256_file(vendor_tar)
    b$vendor_tar_sha256 <- vendor_sha[i]
    b$vendor_tar_bytes <- if (file.exists(vendor_tar)) file.info(vendor_tar)$size else NA_real_
    vm <- file_manifest(file.path(rust_work, "vendor"))
    vendor_manifest_digests[i] <- vm$digest
    b$vendor_content_manifest_digest <- vm$digest
    b$vendor_content_file_count <- vm$count
    add_test(paste0("vendor_build_", i, "_ok"), vst == 0 && pst == 0 && file.exists(vendor_tar) && vm$count > 0,
             list(vendor_status=vst, pack_status=pst, sha256=vendor_sha[i], files=vm$count))

    # 2. clean source-package staging with regenerated archive + committed lock
    pkg_src <- file.path(bdir, "pkg-src")
    clean_stage_copy(pkg_src)
    file.copy(vendor_tar, file.path(pkg_src, "src", "rust", "vendor.tar.xz"))
    staged_lock_sha <- sha256_file(file.path(pkg_src, "src", "rust", "Cargo.lock"))
    b$staged_lock_sha256 <- staged_lock_sha
    b$staged_vendor_tar_sha256 <- sha256_file(file.path(pkg_src, "src", "rust", "vendor.tar.xz"))
    normalize_mtimes(pkg_src)

    build_log <- file.path(bdir, "r-cmd-build.log")
    old_wd <- getwd(); setwd(bdir)
    bst <- system2("R", c("CMD","build","pkg-src"), stdout=build_log, stderr=build_log)
    setwd(old_wd)
    b$build_status <- bst
    b$build_log <- portable_path(build_log)
    raw_tarball <- file.path(bdir, "r28extendrprobe_0.0.0.9000.tar.gz")
    raw_source_sha[i] <- if (file.exists(raw_tarball)) sha256_file(raw_tarball) else NA_character_
    b$raw_source_tarball_sha256 <- raw_source_sha[i]

    # 3. documented deterministic normalization of the raw R CMD build output
    norm_dir <- file.path(bdir, "normalized")
    unlink(norm_dir, recursive=TRUE); dir.create(norm_dir, recursive=TRUE, showWarnings=FALSE)
    xst <- system2("tar", c("-xzf", raw_tarball, "-C", norm_dir), stdout=TRUE, stderr=TRUE)
    norm_pkg <- file.path(norm_dir, "r28extendrprobe")
    desc_path <- file.path(norm_pkg, "DESCRIPTION")
    packaged_replaced <- FALSE
    if (file.exists(desc_path)) {
      desc <- readLines(desc_path, warn=FALSE)
      hit <- grepl("^Packaged:", desc)
      if (any(hit)) { desc[hit] <- PACKAGED_LINE; packaged_replaced <- TRUE }
      writeLines(desc, desc_path)
    }
    normalize_mtimes(norm_dir)
    cand_dir <- file.path(bdir, "candidate")
    dir.create(cand_dir, recursive=TRUE, showWarnings=FALSE)
    candidate <- file.path(cand_dir, "r28extendrprobe_0.0.0.9000.tar.gz")
    clog <- file.path(bdir, "candidate-pack.log")
    cp <- det_pack(norm_dir, "r28extendrprobe", candidate, "gzip", clog)
    cst <- cp$status
    source_sha[i] <- sha256_file(candidate)
    candidate_paths[i] <- candidate
    b$candidate_pack_status <- cst
    b$candidate_pack_tar_status <- cp$tar_status
    b$candidate_pack_comp_status <- cp$comp_status
    b$packaged_line_replaced <- packaged_replaced
    b$source_tarball <- portable_path(candidate)
    b$source_tarball_sha256 <- source_sha[i]
    b$source_tarball_bytes <- if (file.exists(candidate)) file.info(candidate)$size else NA_real_
    add_test(paste0("source_build_", i, "_ok"),
             bst == 0 && attr(xst,"status") %||% 0L == 0 && cst == 0 && packaged_replaced && file.exists(candidate),
             list(build_status=bst, normalize_status=attr(xst,"status") %||% 0L, pack_status=cst,
                  packaged_replaced=packaged_replaced, raw_sha256=raw_source_sha[i], sha256=source_sha[i]))
    build_results[[i]] <- b
  }
  receipt$phases$build_1 <- build_results[[1]]
  receipt$phases$build_2 <- build_results[[2]]
  add_test("vendor_lock_preserved", lock_preserved_all,
           list(committed=committed_lock_sha,
                build_1_before=build_results[[1]]$lock_sha256_before, build_1_after=build_results[[1]]$lock_sha256_after,
                build_2_before=build_results[[2]]$lock_sha256_before, build_2_after=build_results[[2]]$lock_sha256_after))
  add_test("vendor_content_manifests_identical",
           !is.na(vendor_manifest_digests[1]) && identical(vendor_manifest_digests[1], vendor_manifest_digests[2]),
           list(build_1=vendor_manifest_digests[1], build_2=vendor_manifest_digests[2]))
  add_test("vendor_archives_byte_identical",
           !is.na(vendor_sha[1]) && identical(vendor_sha[1], vendor_sha[2]),
           list(build_1=vendor_sha[1], build_2=vendor_sha[2]))
  add_test("source_archives_byte_identical",
           !is.na(source_sha[1]) && identical(source_sha[1], source_sha[2]),
           list(build_1=source_sha[1], build_2=source_sha[2],
                raw_build_1=raw_source_sha[1], raw_build_2=raw_source_sha[2],
                note="Raw R CMD build outputs embed Packaged/gzip timestamps and are not claimed identical; the qualified archives are the documented deterministic normalizations."))
}

repro_vendor_ok <- !is.na(vendor_sha[1]) && identical(vendor_sha[1], vendor_sha[2])
repro_source_ok <- !is.na(source_sha[1]) && identical(source_sha[1], source_sha[2])
receipt$archive_reproducibility <- list(
  vendor_tarball_sha256 = vendor_sha[2] %||% NA_character_,
  source_tarball_sha256 = source_sha[2] %||% NA_character_,
  cargo_lock_sha256 = committed_lock_sha,
  vendor_byte_identical = repro_vendor_ok,
  source_byte_identical = repro_source_ok,
  claim = if (repro_vendor_ok && repro_source_ok) "DEMONSTRATED" else "NOT_DEMONSTRATED",
  scope = paste0("Two independent clean builds (fresh CARGO_HOME, fresh staging, no inherited target/vendor state) on ",
                 Sys.info()[["sysname"]], " ", Sys.info()[["machine"]],
                 "; byte-identity demonstrated only for this platform/toolchain combination. Other platforms NOT_RUN."),
  normalization_recipe = list(
    vendor = "GNU tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner --format=gnu -C <rust-src> -cf <tmp.tar> vendor; then xz -T1 -c <tmp.tar> > vendor.tar.xz (two stages; tar and compressor exit statuses checked separately; compression only after tar succeeds)",
    source = "R CMD build; extract; replace '^Packaged:' DESCRIPTION line with the fixed recorded value; set all mtimes to 1970-01-01T00:00:00Z; GNU tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner --format=gnu -C <normalized> -cf <tmp.tar> r28extendrprobe; then gzip -n -c <tmp.tar> > candidate.tar.gz (two stages; statuses checked separately)",
    packaged_replacement = PACKAGED_LINE,
    rationale = "R CMD build (R 4.6.2 observed) stamps Packaged with current time/user and gzip embeds header time; the qualified source archive is the deterministic normalization of that output, and the installed candidate is exactly those normalized bytes."
  )
)

# --- Phase 3: network-denied install of the SECOND build's exact candidate ---
phase_nd <- list(name="network-denied-install")
netns_mode <<- detect_netns_mode()
nd_available <- netns_mode != "none"
phase_nd$network_denial_available <- nd_available
phase_nd$network_denial_mode <- netns_mode
phase_nd$network_denial_mechanism <- if (nd_available) {
  if (netns_mode=="userns") "unshare --user --net --map-root-user (Linux user+net namespace; loopback only, no external network)"
  else "sudo unshare --net (Linux network namespace as root; loopback up; commands executed as original user; no external network)"
} else "NOT_RUN: no usable Linux network-denial namespace (unshare -Urn and sudo unshare -n unavailable/denied)"
phase_nd$candidate_used <- "build-2"
phase_nd$candidate_sha256 <- source_sha[2]
receipt$phases$network_denial <- phase_nd

nd_log <- file.path(out_dir, "install-network-denied.log")
nd_lib <- file.path(out_dir, "r-lib-network-denied")
unlink(nd_lib, recursive=TRUE); dir.create(nd_lib, recursive=TRUE, showWarnings=FALSE)
nd_extract_dir <- file.path(out_dir, "extract-network-denied")
unlink(nd_extract_dir, recursive=TRUE); dir.create(nd_extract_dir, recursive=TRUE, showWarnings=FALSE)

install_status <- 1L
install_log_txt <- ""
src_tarball <- candidate_paths[2]

fail_install_tests <- function(reason) {
  add_test("network_denial_attempted_network_fails", FALSE, list(reason=reason))
  add_test("network_denial_install", FALSE, list(reason=reason))
  add_test("network_denial_install_used_packaged_archive", FALSE, list(reason=reason))
  add_test("network_denial_install_used_offline_flags", FALSE, list(reason=reason))
  add_test("network_denial_install_no_inherited_target_cache", FALSE, list(reason=reason))
}

if (!nd_available) {
  fail_install_tests(phase_nd$network_denial_mechanism)
} else if (is.na(src_tarball) || !file.exists(src_tarball)) {
  fail_install_tests("build-2 source candidate missing")
} else {
  # attempted-network control in a distinct network namespace
  ctrl_script <- file.path(out_dir, "network-control.R")
  writeLines(c(
    'cat("NETWORK_ATTEMPT\\n")',
    'cat("NETWORK_NAMESPACE=", Sys.readlink("/proc/self/ns/net"), "\\n", sep="")',
    'quit(status=tryCatch({con<-socketConnection("93.184.216.34",80,timeout=2);close(con);1L},error=function(e){cat("NETWORK_DENIED\\n");0L}))'
  ), ctrl_script)
  ctrl <- run_in_netns("Rscript", ctrl_script)
  ctrl_text <- paste(ctrl$out, collapse="\n")
  ns_line <- grep("^NETWORK_NAMESPACE=", ctrl$out, value=TRUE)
  parent_ns <- Sys.readlink("/proc/self/ns/net")
  separate_ns <- length(ns_line) == 1L && !is.na(parent_ns) && nzchar(parent_ns) &&
    !identical(sub("^NETWORK_NAMESPACE=", "", ns_line), parent_ns)
  ctrl_ok <- identical(ctrl$status, 0L) && separate_ns &&
    any(ctrl$out == "NETWORK_ATTEMPT") && any(ctrl$out == "NETWORK_DENIED")
  phase_nd$network_control <- list(command=paste("Rscript", ctrl_script), status=ctrl$status,
    output=ctrl_text, separate_network_namespace=separate_ns,
    expected="executed socket attempt and denial in a distinct network namespace")
  add_test("network_denial_attempted_network_fails", ctrl_ok, phase_nd$network_control)

  # fresh extraction + clean build state
  xt_status <- system2("tar", c("-xzf", src_tarball, "-C", nd_extract_dir), stdout=TRUE, stderr=TRUE)
  extracted <- list.dirs(nd_extract_dir, recursive=FALSE, full.names=TRUE)
  extracted_pkg <- if (length(extracted)==1) extracted[1] else NA_character_
  phase_nd$extracted_pkg <- portable_path(extracted_pkg)
  phase_nd$extract_status <- attr(xt_status, "status") %||% 0L
  pre_install_caches_cleaned <- FALSE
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

  nd_cargo_home <- file.path(out_dir, "cargo-home-network-denied")
  unlink(nd_cargo_home, recursive=TRUE); dir.create(nd_cargo_home, recursive=TRUE, showWarnings=FALSE)
  install_env <- c(
    "CARGO_NET_OFFLINE=true",
    paste0("CARGO_HOME=", nd_cargo_home),
    paste0("PATH=", Sys.getenv("PATH")),
    paste0("HOME=", Sys.getenv("HOME")),
    paste0("R_LIBS_USER=", nd_lib)
  )
  inst <- run_in_netns("R", c("CMD","INSTALL","--no-test-load", paste0("--library=", nd_lib), extracted_pkg),
                       stdout=nd_log, stderr=nd_log, env=install_env)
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

# --- Phase 4: R-native checks on the installed package ---
phase_r <- list(name="r-native-installed-network-denied")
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

# --- Phase 5: artifact-corruption and accounting controls ---
phase_neg <- list(name="negative-controls")
nd_env <- c("CARGO_NET_OFFLINE=true", paste0("PATH=", Sys.getenv("PATH")), paste0("HOME=", Sys.getenv("HOME")))
run_install_cmd <- function(args, stdout, stderr, env) {
  if (nd_available) run_in_netns("R", args, stdout=stdout, stderr=stderr, env=env)
  else list(status=system2("R", args, stdout=stdout, stderr=stderr, env=env))
}

# 5a. missing archive fails with the expected diagnostic
neg_dir <- file.path(out_dir, "neg-missing-archive")
dir.create(neg_dir, recursive=TRUE, showWarnings=FALSE)
neg_pkg <- file.path(neg_dir, "probe-pkg")
clean_stage_copy(neg_pkg)
neg_log <- file.path(out_dir, "neg-missing-archive.log")
dir.create(file.path(neg_dir,"lib"), recursive=TRUE, showWarnings=FALSE)
neg_res <- run_install_cmd(c("CMD","INSTALL","--no-test-load", paste0("--library=", file.path(neg_dir,"lib")), neg_pkg), neg_log, neg_log, nd_env)
neg_txt <- if (file.exists(neg_log)) paste(readLines(neg_log, warn=FALSE), collapse="\n") else ""
saw_missing <- grepl("no rust/vendor.tar.xz", neg_txt, fixed=TRUE)
add_test("negative_control_missing_archive_fails", neg_res$status != 0 && saw_missing,
         list(status=neg_res$status, saw_error=saw_missing, network_denied=nd_available))

# 5b. corrupt archive fails with the expected extraction diagnostic
neg2_dir <- file.path(out_dir, "neg-corrupt-archive")
dir.create(neg2_dir, recursive=TRUE, showWarnings=FALSE)
neg2_pkg <- file.path(neg2_dir, "probe-pkg")
clean_stage_copy(neg2_pkg)
writeBin(charToRaw("not-a-valid-xz-archive"), file.path(neg2_pkg, "src", "rust", "vendor.tar.xz"))
neg2_log <- file.path(out_dir, "neg-corrupt-archive.log")
dir.create(file.path(neg2_dir,"lib"), recursive=TRUE, showWarnings=FALSE)
neg2_res <- run_install_cmd(c("CMD","INSTALL","--no-test-load", paste0("--library=", file.path(neg2_dir,"lib")), neg2_pkg), neg2_log, neg2_log, nd_env)
neg2_txt <- if (file.exists(neg2_log)) paste(readLines(neg2_log, warn=FALSE), collapse="\n") else ""
saw_corrupt <- grepl("ERROR: cannot extract rust/vendor.tar.xz", neg2_txt, fixed=TRUE)
add_test("negative_control_corrupt_archive_fails", neg2_res$status != 0 && saw_corrupt,
         list(status=neg2_res$status, saw_error=saw_corrupt, network_denied=nd_available))

# 5c. tampered vendored crate file: valid xz, changed content -> cargo checksum failure
tamper_ok <- FALSE
tamper_detail <- list(reason="not attempted")
if (pack_tools_ok && dir.exists(file.path(out_dir, "build-2", "rust-src", "vendor"))) {
  vendor_orig <- file.path(out_dir, "build-2", "rust-src", "vendor")
  crates <- sort(list.dirs(vendor_orig, recursive=FALSE, full.names=FALSE))
  victim_file <- NA_character_
  for (cr in crates) {
    rs <- sort(list.files(file.path(vendor_orig, cr), pattern="\\.rs$", recursive=TRUE, full.names=FALSE))
    if (length(rs)) { victim_file <- file.path(cr, rs[1]); break }
  }
  if (!is.na(victim_file)) {
    neg3_dir <- file.path(out_dir, "neg-tampered-vendor")
    unlink(neg3_dir, recursive=TRUE); dir.create(neg3_dir, recursive=TRUE, showWarnings=FALSE)
    tamper_rust <- file.path(neg3_dir, "rust-src")
    dir.create(tamper_rust, recursive=TRUE, showWarnings=FALSE)
    file.copy(vendor_orig, tamper_rust, recursive=TRUE)
    vf <- file.path(tamper_rust, "vendor", victim_file)
    orig_sha <- sha256_file(vf)
    raw <- readBin(vf, "raw", n=file.info(vf)$size)
    flip_at <- max(1L, as.integer(length(raw) %/% 2L))
    raw[flip_at] <- as.raw(bitwXor(as.integer(raw[flip_at]), 0xFFL))
    writeBin(raw, vf)
    tampered_sha <- sha256_file(vf)
    tampered_tar <- file.path(neg3_dir, "vendor-tampered.tar.xz")
    tp <- det_pack(tamper_rust, "vendor", tampered_tar, "xz", file.path(neg3_dir, "pack.log"))
    tpst <- tp$status
    neg3_pkg <- file.path(neg3_dir, "probe-pkg")
    clean_stage_copy(neg3_pkg)
    file.copy(tampered_tar, file.path(neg3_pkg, "src", "rust", "vendor.tar.xz"), overwrite=TRUE)
    neg3_log <- file.path(out_dir, "neg-tampered-vendor.log")
    dir.create(file.path(neg3_dir,"lib"), recursive=TRUE, showWarnings=FALSE)
    neg3_res <- run_install_cmd(c("CMD","INSTALL","--no-test-load", paste0("--library=", file.path(neg3_dir,"lib")), neg3_pkg), neg3_log, neg3_log, nd_env)
    neg3_txt <- if (file.exists(neg3_log)) paste(readLines(neg3_log, warn=FALSE), collapse="\n") else ""
    saw_checksum <- grepl("checksum", neg3_txt, ignore.case=TRUE)
    tamper_ok <- tpst == 0 && !identical(orig_sha, tampered_sha) && neg3_res$status != 0 && saw_checksum
    tamper_detail <- list(victim=victim_file, flip_offset=flip_at, orig_sha256=orig_sha, tampered_sha256=tampered_sha,
                          pack_status=tpst, install_status=neg3_res$status, saw_checksum_error=saw_checksum,
                          network_denied=nd_available, log=portable_path(neg3_log))
  } else {
    tamper_detail <- list(reason="no .rs file found in vendored crates")
  }
} else {
  tamper_detail <- list(reason="build-2 vendor directory unavailable (pack tools missing or build failed)")
}
add_test("negative_control_tampered_vendor_checksum_fails", tamper_ok, tamper_detail)

# 5d. tampered source tarball: digest mismatch detected AND extraction fails
tamper2_ok <- FALSE
tamper2_detail <- list(reason="not attempted")
if (!is.na(src_tarball) && file.exists(src_tarball)) {
  neg4_dir <- file.path(out_dir, "neg-tampered-source")
  unlink(neg4_dir, recursive=TRUE); dir.create(neg4_dir, recursive=TRUE, showWarnings=FALSE)
  tampered_src <- file.path(neg4_dir, "candidate-tampered.tar.gz")
  file.copy(src_tarball, tampered_src)
  sz <- file.info(tampered_src)$size
  con <- file(tampered_src, "r+b"); seek(con, where=sz-4, origin="start")
  byte <- readBin(con, "raw", n=1L)
  seek(con, where=sz-4, origin="start")
  writeBin(as.raw(bitwXor(as.integer(byte), 0xFFL)), con)
  close(con)
  recorded_sha <- source_sha[2]
  tampered_sha2 <- sha256_file(tampered_src)
  digest_detected <- !identical(recorded_sha, tampered_sha2)
  xdir <- file.path(neg4_dir, "extract"); dir.create(xdir)
  xout <- system2("tar", c("-xzf", tampered_src, "-C", xdir), stdout=TRUE, stderr=TRUE)
  xstatus <- attr(xout, "status") %||% 0L
  tamper2_ok <- digest_detected && xstatus != 0
  tamper2_detail <- list(recorded_sha256=recorded_sha, tampered_sha256=tampered_sha2,
                         digest_mismatch_detected=digest_detected, flip_offset=sz-4,
                         extract_status=xstatus, extract_output=paste(xout, collapse="\n"))
} else {
  tamper2_detail <- list(reason="build-2 candidate missing")
}
add_test("negative_control_tampered_source_tarball_detected", tamper2_ok, tamper2_detail)

# 5e. pack failure propagation: a failing tar stage must NOT be masked by a
# successful compressor (regression control for the PR #42 review finding).
pf_ok <- FALSE
pf_detail <- list(reason="not attempted")
if (pack_tools_ok) {
  pf_dir <- file.path(out_dir, "neg-pack-failure")
  unlink(pf_dir, recursive=TRUE); dir.create(pf_dir, recursive=TRUE, showWarnings=FALSE)
  pf_out <- file.path(pf_dir, "should-not-exist.tar.xz")
  pf <- det_pack(pf_dir, "no-such-member", pf_out, "xz", file.path(pf_dir, "pack.log"))
  pf_ok <- !isTRUE(pf$status == 0) && !isTRUE(pf$tar_status == 0) && !file.exists(pf_out)
  pf_detail <- list(status=pf$status, tar_status=pf$tar_status, comp_status=pf$comp_status,
                    output_absent=!file.exists(pf_out),
                    expected="nonexistent tar member fails; failure propagates; no output archive produced")
} else {
  pf_detail <- list(reason="pack tools unavailable")
}
add_test("negative_control_pack_failure_propagates", pf_ok, pf_detail)

# 5f. acceptance accounting fail-closed
s0 <- evaluate_summary(list(), REQUIRED_TESTS)
s1 <- evaluate_summary(list(list(name=REQUIRED_TESTS[1], ok=TRUE)), REQUIRED_TESTS)
sdup <- evaluate_summary(list(list(name="a",ok=TRUE), list(name="a",ok=TRUE)), c("a"))
smiss <- evaluate_summary(lapply(REQUIRED_TESTS[REQUIRED_TESTS != "raw_echo"], function(n) list(name=n, ok=TRUE)), REQUIRED_TESTS)
sfail <- evaluate_summary(lapply(REQUIRED_TESTS, function(n) list(name=n, ok=!identical(n,"raw_echo"))), REQUIRED_TESTS)
sextra <- evaluate_summary(c(lapply(REQUIRED_TESTS, function(n) list(name=n, ok=TRUE)),
                             list(list(name="unregistered", ok=TRUE))), REQUIRED_TESTS)
svalid <- evaluate_summary(lapply(REQUIRED_TESTS, function(n) list(name=n, ok=TRUE)), REQUIRED_TESTS)
fail_closed_ok <- identical(svalid$status,"PASS") && identical(sextra$status,"FAIL") && identical(sextra$unexpected_names,"unregistered") && identical(s0$status,"FAIL") && identical(s1$status,"FAIL") && identical(sdup$status,"FAIL") && identical(smiss$status,"FAIL") && identical(sfail$status,"FAIL")
add_test("negative_control_receipt_summary_fail_closed", fail_closed_ok, list(zero=s0$status, single=s1$status, dup=sdup$status, missing=smiss$status, one_failure=sfail$status, extra=sextra$status, valid=svalid$status))
receipt$phases$negative_controls <- phase_neg

# --- Summary / receipt ---
receipt$portability_note <- "Absolute paths sanitized where practical via <probe> prefix; receipt records platform/tool identities and the full input manifest for independent re-verification."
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
