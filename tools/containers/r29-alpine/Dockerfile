# syntax=docker/dockerfile:1
# Tools-R #29 · reproducible Alpine/musl runtime acceptance path (native
# linux/arm64; David's 2026-12-17 direction: Alpine primary, Debian slim the
# measured fallback). Multi-stage: the Rust/extendr engine builds OFFLINE from
# the vendored core-v0.4.0 lane in the builder ONLY; the runtime stage carries
# nothing but the R interpreter, ca-certificates and the installed library —
# no compilers, no cargo, no crate sources, no test tooling.
#
# Base is pinned by digest (the value alpine:3.22 resolved to for
# linux/arm64 when the 2026-12-08 candidate and this recipe were built; the
# registry still served the same index digest when the recipe was committed).
ARG BASE=alpine:3.22@sha256:49340b346798875b5592e5d420241f2f9cfba5f47e62ebb1446a1b34734e898f

FROM ${BASE} AS builder
ENV R_LIBS_USER=/rlib
# Alpine ships R as the UPPERCASE package `R`/`R-dev` in community (the
# original Dec-7 probe wrongly queried lowercase `r`; corrected 2026-12-08,
# see #29). The apk set below is the proven Dec-8 builder set.
RUN apk add --no-cache bash R R-dev rust cargo build-base linux-headers git curl \
      coreutils ca-certificates pkgconf openssl-dev \
    && mkdir -p /work/out /rlib /outside
COPY . /repo
RUN bash /repo/tools/containers/r29-alpine/verify-and-build.sh

FROM ${BASE} AS runtime
ENV R_LIBS_SITE=/opt/R-library
RUN apk add --no-cache R ca-certificates && mkdir -p /opt/R-library
COPY --from=builder /rlib /opt/R-library

FROM runtime AS test
RUN apk add --no-cache bash R-dev linux-headers build-base curl ca-certificates libuv-dev \
    && Rscript -e 'install.packages("testthat", repos="https://cloud.r-project.org", Ncpus=4)' >/tmp/testthat.log 2>&1 \
    && grep -q 'DONE (testthat)' /tmp/testthat.log
COPY --from=builder /work/out /out
COPY tools/containers/r29-alpine/run-runtime-qual.sh /out/run-runtime-qual.sh
CMD ["bash", "/out/run-runtime-qual.sh"]
