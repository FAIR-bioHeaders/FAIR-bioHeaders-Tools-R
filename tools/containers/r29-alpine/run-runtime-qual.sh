#!/usr/bin/env bash
# Tools-R #29 Linux runtime-stage qualification (Alpine musl primary lane;
# the same script is used for the Debian slim fallback lane).
# Executes the EXISTING shared native-check harness against the INSTALLED
# package outside any checkout (cwd contains spaces; only the built source
# TARBALL is unpacked), plus the packaged testthat suite.
set -uo pipefail
echo "== identities =="
uname -srm
grep PRETTY /etc/os-release
if [ -e /lib/ld-musl-"$(uname -m)".so.1 ]; then
  echo "libc=musl $(ldd --version 2>&1 | grep -m1 -iE 'version' || true)"
else
  echo "libc=glibc $(ldd --version 2>&1 | head -1)"
fi
R --version | head -1
if command -v cargo rustc >/dev/null 2>&1; then echo "TOOLCHAIN-PRESENT (runtime must be minimal)"; exit 3; fi
echo "TOOLCHAIN-ABSENT-IN-RUNTIME"
sha256sum /opt/R-library/FAIRbioHeadersTools/libs/*.so

echo "== extract the exact source package (tarball, not a checkout) =="
mkdir -p /work && tar -xzf /out/FAIRbioHeadersTools_0.1.0.tar.gz -C /work

echo "== existing R-native installed checks (subprocess each; spaced cwd) =="
OUTC="/tmp/out side"
mkdir -p "$OUTC"
rc_all=0
for c in vectors registration loadunload missing; do
  if Rscript /out/run-native-check.R /opt/R-library "$OUTC" "$c"; then
    echo "CHECK $c: subprocess OK"
  else
    echo "CHECK $c: FAILED"; rc_all=1
  fi
done

echo "== packaged testthat suite (from the tarball's tests, installed lib) =="
Rscript -e 'suppressMessages(library(testthat)); res <- test_dir("/work/FAIRbioHeadersTools/tests/testthat", package = "FAIRbioHeadersTools", reporter = "summary", stop_on_failure = FALSE); df <- as.data.frame(res); cat("TESTTHAT totals: files_ok", sum(df$failed)==0 && all(df$warning < 1000), "| tests", sum(df$nb), "| failed", sum(df$failed), "| skipped", sum(df$skipped), "\n"); if (sum(df$failed) > 0) quit(status = 1)' || rc_all=1

[ $rc_all -eq 0 ] && echo "RUNTIME-QUAL-OK" || { echo "RUNTIME-QUAL-FAIL"; exit 1; }
