# SPDX-License-Identifier: MPL-2.0
# Pure/native-process helpers shared by the qualification probe and its controls.

is_native_windows <- function(os_type = .Platform$OS.type) identical(os_type, "windows")

cap <- function(cmd, args, env = character(), stdout = NULL) {
  e <- env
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

split_out <- function(x) {
  if (length(x) == 1 && grepl("\n", x)) strsplit(x, "\r?\n")[[1]] else x
}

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
