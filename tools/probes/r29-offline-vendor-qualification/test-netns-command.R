# Command transport regression only: wrappers do not provide network isolation.
expressions <- parse('tools/probes/r29-offline-vendor-qualification/run-network-denial-qualification.R')
for (expression in expressions) {
  if (is.call(expression) && identical(expression[[1]], as.name('<-')) && is.symbol(expression[[2]]) &&
      as.character(expression[[2]]) %in% c('%||%', 'run_in_netns')) eval(expression)
}
root <- tempfile('netns command with spaces ')
dir.create(root)
wrappers <- c(
  sudo='[ "$1" = "-n" ] && shift; exec "$@"',
  unshare='while [ "$1" != "--" ]; do shift; done; shift; exec "$@"',
  ip='exit 0',
  setpriv='while [ "$1" != "--" ]; do shift; done; shift; exec "$@"'
)
for (name in names(wrappers)) {
  file <- file.path(root, name)
  writeLines(c('#!/bin/sh', wrappers[[name]]), file)
  Sys.chmod(file, '0755')
}
Sys.setenv(PATH=paste(root, Sys.getenv('PATH'), sep=.Platform$path.sep))
for (mode in c('userns','sudo-netns')) {
  netns_mode <- mode
  result <- suppressWarnings(run_in_netns('Rscript', c('-e', 'cat("EXECUTED\\n");quit(status=23L)')))
  stopifnot(identical(result$status, 23L), any(result$out == 'EXECUTED'))
  script <- file.path(root, 'script with spaces.R')
  writeLines('cat(Sys.getenv("CONTROL_VALUE"));quit(status=24L)', script)
  log <- file.path(root, 'output with spaces.txt')
  result <- suppressWarnings(run_in_netns('Rscript', script, stdout=log, stderr=log,
                                        env='CONTROL_VALUE=two words'))
  stopifnot(identical(result$status, 24L), identical(readLines(log, warn=FALSE), 'two words'))
}
unlink(root, recursive=TRUE)
cat('Both namespace command paths execute raw expressions and preserve arguments/env with spaces\n')
