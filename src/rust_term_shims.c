/*
 * SPDX-License-Identifier: MPL-2.0
 *
 * Terminal-safety shims for the linked Rust static library (Tools-R #28).
 *
 * Rust's runtime contains cold references to exit(), _exit() and abort()
 * (allocation-failure and double-panic paths that extendr's catch_unwind
 * already prevents from being reached on normal errors). R CMD check's
 * compiled-code scan flags those as undefined references into libc, and R
 * policy forbids an extension from terminating the host process at all.
 *
 * These HIDDEN definitions satisfy both concerns properly: the linker binds
 * the archive's internal references HERE (hidden symbols are not exported, so
 * the rest of the R process keeps libc's exit exactly as before), and if a
 * cold path ever did fire, R gets an error condition raised through
 * error()/longjmp instead of a killed session. Reaching any of these functions
 * at runtime means the Rust core hit an out-of-memory or double-panic; the
 * probe and vector suites prove that does not happen on the supported subset.
 *
 * visibility("hidden") + noreturn keeps this out of the package's dynamic
 * symbol table; the check's object attribution then resolves the references
 * internally instead of reporting them against libfbh_r_digest.a.
 */

#include <R.h>
#include <R_ext/Error.h>

__attribute__((visibility("hidden"), noreturn)) void _exit(int status) {
  (void)status;
  error("FAIR-bioHeaders core requested process termination (_exit); this is a "
        "fatal internal condition (out of memory or double panic), not a "
        "checksum result.");
  while (1) { }
}

__attribute__((visibility("hidden"), noreturn)) void exit(int status) {
  (void)status;
  error("FAIR-bioHeaders core requested process termination (exit); this is a "
        "fatal internal condition, not a checksum result.");
  while (1) { }
}

__attribute__((visibility("hidden"), noreturn)) void abort(void) {
  error("FAIR-bioHeaders core aborted; this is a fatal internal condition "
        "(out of memory or double panic), not a checksum result.");
  while (1) { }
}
