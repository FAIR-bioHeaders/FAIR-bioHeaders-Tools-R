#!/usr/bin/env bash
# Tools-R #29 Alpine lane, builder stage: verify the vendored Rust lane from
# the git object database, build the exact source package, and install it
# with an OFFLINE cargo build. Executed inside the container only.
set -euo pipefail
cd /repo
git rev-parse HEAD > /work/out/head.txt
mkdir -p /work/src
git -c core.autocrlf=false -c core.eol=lf archive --format=tar HEAD | tar -x -C /work/src

# Alpine ships NO CRAN companion packages (Debian's r-cran-* apt sets do):
# the vendor verifier itself needs digest+jsonlite, and the package Imports
# need yaml as well. Build them from CRAN source first (R-package
# dependencies only; the vendored Rust lane stays fully offline).
Rscript -e 'options(warn=1); install.packages(c("digest","jsonlite","yaml"), repos="https://cloud.r-project.org", Ncpus=4)' > /work/out/rdeps-install.log 2>&1
grep -q 'DONE (digest)' /work/out/rdeps-install.log
grep -q 'DONE (jsonlite)' /work/out/rdeps-install.log
grep -q 'DONE (yaml)' /work/out/rdeps-install.log

Rscript /repo/tools/containers/r29-alpine/verify-vendor.R /repo /work/src | tee /work/out/vendor-verify.txt

# jsonvalidate has no Alpine binary; build from CRAN against system V8/curl.
# This is an R-package dependency, NOT part of the vendored Rust lane (the
# engine tree stays offline --locked; the netns lane owns that mechanism).
Rscript -e 'options(warn=1); install.packages("jsonvalidate", repos="https://cloud.r-project.org")' > /work/out/jsonvalidate-install.log 2>&1
grep -q 'DONE (jsonvalidate)' /work/out/jsonvalidate-install.log
Rscript -e 'cat("JSONVALIDATE-VERSION:", as.character(packageVersion("jsonvalidate")), "\n")' | tee /work/out/jsonvalidate-version.txt

export CARGO_NET_OFFLINE=true
cd /work/src
R CMD build --no-build-vignettes --no-manual . > /work/out/cmd-build.log 2>&1
tb="$(ls /work/src/FAIRbioHeadersTools_*.tar.gz)"
mv "$tb" /work/out/
bn="$(basename "$tb")"
printf '%s %s %s\n' "$bn" "$(wc -c < "/work/out/$bn" | tr -d ' ')" "$(sha256sum "/work/out/$bn" | cut -d' ' -f1)" > /work/out/pkg.txt

R CMD INSTALL --preclean --library=/rlib "/work/out/$bn" > /work/out/cmd-install.log 2>&1
grep -q 'DONE.*FAIRbioHeadersTools' /work/out/cmd-install.log

# tarball hygiene (windows-probe discipline): rust lane in, tools/ out.
LIST="$(tar -tzf "/work/out/$bn")"
# Pure-bash matching: ANY `producer | grep -q` can SIGPIPE the writer under
# pipefail (observed twice: exit 141 even with a builtin echo).
[[ $LIST == *"FAIRbioHeadersTools/src/rust/vendor.tar.xz"* ]] || { echo "TARBALL-MISSING-VENDOR"; exit 1; }
[[ $LIST == *"PROVENANCE-RUST.json"* ]] || { echo "TARBALL-MISSING-PROVENANCE"; exit 1; }
[[ $LIST != *"FAIRbioHeadersTools/tools/"* ]] || { echo "TARBALL-CONTAINS-TOOLS"; exit 1; }
echo "TARBALL-HYGIENE-OK entries=$(printf '%s\n' "$LIST" | wc -l | tr -d ' ')"

cp /repo/tools/probes/r29-windows-qualification/run-native-check.R /work/out/
sha256sum /work/out/run-native-check.R | cut -d' ' -f1 > /work/out/harness-sha.txt
find /rlib -name '*.so' -exec sha256sum {} \; > /work/out/installed-so.txt
echo "BUILDER-OK"
