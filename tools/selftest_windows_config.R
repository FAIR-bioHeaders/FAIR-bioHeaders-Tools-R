#!/usr/bin/env Rscript
# SPDX-License-Identifier: MPL-2.0
# POSIX mock controls for configure.win; NOT Windows/Rtools build qualification.
repo <- normalizePath(".")
base_path <- Sys.getenv("PATH")
cases <- list(
  list(host="x86_64-pc-windows-gnu",targets="",ok=TRUE),
  list(host="x86_64-pc-windows-msvc",targets="",ok=FALSE),
  list(host="x86_64-pc-windows-msvc",targets="x86_64-pc-windows-gnu",ok=TRUE),
  list(host="aarch64-pc-windows-msvc",targets="x86_64-pc-windows-gnu",ok=FALSE))
for (case in cases) {
  tmp <- tempfile("windows-config-");dir.create(tmp)
  dir.create(file.path(tmp,"bin"));dir.create(file.path(tmp,"src"))
  stopifnot(file.copy(file.path(repo,"src/Makevars.win.in"),file.path(tmp,"src/Makevars.win.in")))
  mocks <- list(customcargo="exit 0",rustc='printf "release: 1.85.0\\nhost: %s\\n" "$R44_HOST"',
                rustup='printf "%s\\n" "$R44_TARGETS"')
  for(n in names(mocks)) {
    f<-file.path(tmp,"bin",n);writeLines(c("#!/bin/sh",mocks[[n]]),f);Sys.chmod(f,"0755")
  }
  Sys.setenv(PATH=paste(file.path(tmp,"bin"),base_path,sep=.Platform$path.sep),
             CARGO=file.path(tmp,"bin/customcargo"), R44_HOST=case$host,
             R44_TARGETS=case$targets, CARGO_BUILD_TARGET="x86_64-pc-windows-msvc")
  old<-getwd();setwd(tmp)
  status<-system2("sh",shQuote(file.path(repo,"configure.win")),stdout="configure.log",stderr="configure.err")
  setwd(old)
  stopifnot((status==0L)==case$ok)
  out<-file.path(tmp,"src/Makevars.win")
  if(case$ok) {
    m<-readLines(out)
    stopifnot(!any(grepl("@(CARGO|RUST_TRIPLE_SUB|RUST_TARGET_FLAG|RUST_SYS_LIBS)@",m)),
      any(grepl(paste0("RUST_CARGO = ",file.path(tmp,"bin/customcargo")),m,fixed=TRUE)),
      any(grepl("--target x86_64-pc-windows-gnu",m,fixed=TRUE)),
      any(grepl("rust/target/x86_64-pc-windows-gnu/release/libfbh_r_digest.a",m,fixed=TRUE)),
      any(grepl("-Wl,--no-whole-archive -Wl,--allow-multiple-definition -ladvapi32",m,fixed=TRUE)))
  } else stopifnot(!file.exists(out))
  unlink(tmp,recursive=TRUE)
}
cat("Windows configuration controls: 4/4 passed (mocked; native Windows NOT_RUN)\n")
