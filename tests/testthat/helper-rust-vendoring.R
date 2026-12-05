# SPDX-License-Identifier: MPL-2.0
# Shared by primary tests and the source-only generator/CLI; included in tarballs.
rust_manifest_digest <- function(man) {
  text <- paste0(paste(paste(man$sha256,man$file,sep="  "),collapse="\n"),"\n")
  digest::digest(charToRaw(text),algo="sha256",serialize=FALSE)
}
verify_rust_vendoring <- function(root = "src/rust") {
  problems <- character()
  say <- function(...) problems <<- c(problems, paste0(...))
  prov_path <- file.path(root, "PROVENANCE-RUST.json")
  if (!file.exists(prov_path)) return(c(paste("missing", prov_path)))
  prov <- jsonlite::fromJSON(prov_path, simplifyDataFrame = TRUE)
  man <- prov$engine$manifest
  engine <- file.path(root, "engine")
  disk <- list.files(engine, recursive = TRUE, all.files = TRUE, include.dirs = FALSE)
  # The immutable engine snapshot has no generated build directories. Audit
  # every file; adapter target/vendor directories are outside this subtree.
  required_cols <- c("file", "sha256", "bytes", "origin", "tag_sha256")
  if (!is.data.frame(man) || !all(required_cols %in% names(man)) ||
      !nrow(man) || !is.numeric(prov$engine$manifest_files) ||
      length(prov$engine$manifest_files)!=1L || !is.finite(prov$engine$manifest_files) ||
      prov$engine$manifest_files!=nrow(man) ||
      anyNA(man$file) || anyDuplicated(man$file) ||
      !identical(man$file, sort(man$file, method="radix"))) {
    return("invalid engine manifest schema, sorted file set or count")
  }
  listed <- man$file
  if (length(setdiff(disk, listed))) say("engine files on disk but NOT in manifest: ",
                                      paste(setdiff(disk, listed), collapse = ", "))
  if (length(setdiff(listed, disk))) say("manifest files missing from engine tree: ",
                                      paste(setdiff(listed, disk), collapse = ", "))
  if (length(problems)) return(problems)
  if (any(nzchar(Sys.readlink(file.path(engine, disk)))))
    return("engine snapshot contains a symlink")
  aggregate <- rust_manifest_digest(man)
  if (!identical(aggregate, prov$engine$engine_tree_sha256_sorted_paths))
    say("engine manifest aggregate digest mismatch")
  for (i in seq_len(nrow(man))) {
    f <- file.path(engine, man$file[i])
    if (!file.exists(f)) next
    st <- file.info(f)
    if (isTRUE(as.integer(st$size) != as.integer(man$bytes[i])))
      say("size differs for ", man$file[i])
    got <- unname(digest::digest(f, algo = "sha256", file = TRUE))
    if (!identical(got, man$sha256[i])) say("sha256 differs for ", man$file[i])
    origin <- man$origin[i]
    if (!origin %in% c("tag-identical", "narrowed-from-tag"))
      say("unknown origin for ", man$file[i])
    if (!is.character(man$tag_sha256[i]) || is.na(man$tag_sha256[i]) ||
        !grepl("^[0-9a-f]{64}$", man$tag_sha256[i]))
      say("file without valid recorded tag digest: ", man$file[i])
    if (origin == "tag-identical" && !identical(man$sha256[i],man$tag_sha256[i]))
      say("tag-identical digest mismatch: ",man$file[i])
  }
  if (!identical(as.character(prov$engine$narrowing$files_changed), "Cargo.toml"))
    say("only Cargo.toml workspace narrowing is permitted")
  nallowed <- sum(man$origin == "narrowed-from-tag")
  recorded <- length(prov$engine$narrowing$files_changed)
  if (!identical(sort(man$file[man$origin=="narrowed-from-tag"]),
                 sort(as.character(prov$engine$narrowing$files_changed))))
    say("narrowing exception names differ")
  if (nallowed != recorded) say("narrowing exception count ", recorded,
                                " != narrowed files in manifest ", nallowed)
  arch <- file.path(root, "vendor.tar.xz")
  if (!file.exists(arch)) say("missing vendor.tar.xz") else {
    if (!identical(unname(digest::digest(arch, algo = "sha256", file = TRUE)),
                   prov$registry$vendor_archive_sha256))
      say("vendor.tar.xz digest differs from provenance")
  }
  lock <- file.path(root, "Cargo.lock")
  if (!file.exists(lock)) say("missing Cargo.lock") else {
    if (!identical(unname(digest::digest(lock, algo = "sha256", file = TRUE)),
                   prov$registry$cargo_lock_sha256))
      say("Cargo.lock digest differs from provenance")
  }
  problems
}
