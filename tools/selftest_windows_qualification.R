#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
# Portable controls only; this is not native Windows qualification.
root <- normalizePath(".", mustWork = TRUE)
probe <- file.path(root, "tools/probes/r29-windows-qualification")
source(file.path(probe, "qualification-helpers.R"))
stopifnot(is_native_windows("windows"), !is_native_windows("unix"))
rust <- split_out("rustc 1.85.0\r\nhost: x86_64-pc-windows-msvc\r\nrelease: 1.85.0\r\n")
stopifnot(identical(grep("^host:", rust, value = TRUE), "host: x86_64-pc-windows-msvc"),
          identical(grep("^release:", rust, value = TRUE), "release: 1.85.0"))
cases <- lapply(REQUIRED, function(name) list(name = name, ok = TRUE))
stopifnot(identical(evaluate_summary(cases, REQUIRED)$status, "PASS"))
for (name in REQUIRED) {
  missing <- Filter(function(x) x$name != name, cases)
  summary <- evaluate_summary(missing, REQUIRED)
  stopifnot(identical(summary$status, "FAIL"), identical(summary$missing_required, name))
}
failed <- cases; failed[[1]]$ok <- FALSE
stopifnot(evaluate_summary(failed, REQUIRED)$status == "FAIL",
          evaluate_summary(c(cases, cases[1]), REQUIRED)$status == "FAIL",
          evaluate_summary(c(cases, list(list(name = "extra", ok = TRUE))), REQUIRED)$status == "FAIL",
          evaluate_summary(list(), REQUIRED)$status == "FAIL")
# Real Rscript invocation with spaces in script, cwd, library and argument paths.
control <- tempfile("qualification controls "); dir.create(control)
script <- file.path(control, "argument echo.R")
output <- file.path(control, "observed args.txt")
writeLines('writeLines(commandArgs(TRUE)[-1], commandArgs(TRUE)[1])', script)
rscript <- file.path(R.home("bin"), "Rscript")
result <- cap(rscript, c("--vanilla", shQuote(script), shQuote(output), shQuote("value with spaces")))
stopifnot(result$status == 0L, identical(readLines(output), "value with spaces"))
for (file in list.files(probe, pattern = "[.]R$", full.names = TRUE)) invisible(parse(file))
unlink(control, recursive = TRUE)
cat("Windows qualification controls: OS, multiline identities, closed-set mutations, quoted Rscript arguments PASS (portable; native Windows NOT_RUN)\n")
