# Tools-R #28: native acceptance for the extendr lane over the shared Rust
# core. Expected digests are independent `openssl dgst -sha512-256` values
# (recorded 2026-12-04 in the PR evidence), not engine self-produced numbers:
# engine and openssl must agree, and the public API must produce them.

sha_256 <- function(hex) {
  toks <- strsplit(gsub("(..)", "\\1 ", hex), " ")[[1L]]
  toks <- toks[nzchar(toks)]
  as.raw(strtoi(toks, 16L))
}

test_that("SHA-512/256 lane matches independent openssl vectors exactly (raw/hex/b64)", {
  vectors <- list(
    list(hex = "", want = "c672b8d1ef56ed28ab87c3622c5114069bdd3ad7b8f9737498d0c01ecef0967a"),
    list(hex = "616263", want = "53048e2681941ef99b2e29b76b4c7dabe4c2d0c634fc6d46e0e2f13107e7af23"),
    list(
      hex = paste(as.character(charToRaw("the quick brown fox jumps over the lazy dog")),
                  collapse = ""),
      want = paste0("fd2fa37b3273cbb23bfdc2f3538c91e427b530ed4f414de9f6",
                    "6c20b89077caf5")
    )
  )
  for (v in vectors) {
    bytes <- sha_256(v$hex)
    expect_identical(bh_sha512_256(bytes, encoding = "hex"), v$want)
    expect_identical(unname(bh_sha512_256(bytes, encoding = "raw")), sha_256(v$want))
    expect_identical(
      bh_sha512_256(bytes, encoding = "b64"),
      bh_sha512_256_b64(bytes)
    )
    # rule R4 canonical padded base64 shape:
    b64 <- bh_sha512_256(bytes, encoding = "b64")
    expect_match(b64, "^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$")
    expect_equal(nchar(b64), 44L)
  }
})

test_that("exact bytes: embedded NUL, high bytes and 1 MB+ reach the engine unharmed", {
  nul <- as.raw(c(0x00))
  expect_identical(
    bh_sha512_256(nul, "hex"),
    paste0("10baad1713566ac2333467bddb0597dec9066120dd72ac2dcb839422",
           "1dcbe43d")
  )
  expect_identical(
    bh_sha512_256(as.raw(c(0x00, 0x01, 0x02)), "hex"),
    paste0("daca0762a6678e4e26cb8a893d71d72cf3239e29cc837629590b8462",
           "5dec14af")
  )
  high <- as.raw(c(0x80, 0x81, 0xff, 0x00, 0x41)) # deliberately not valid UTF-8
  expect_identical(
    bh_sha512_256(high, "hex"),
    paste0("8ddf596f39728a119ab2ddf627cc7acea87e6f7cb9c0bb29c0d86f26",
           "bf862007")
  )
  big <- as.raw(rep_len(0:255L, 1000003L))
  expect_identical(
    bh_sha512_256(big, "hex"),
    paste0("02f75af40e13284b663cd5ce3b0709ad0082f5e4ea406a387c95b87a",
           "7e459f37")
  )
})

test_that("backend is the linked Rust engine; no legacy fallback is reachable", {
  backend <- bh_digest_backend()
  expect_identical(backend$backend, "rust/extendr/fair-bioheaders-tools")
  expect_identical(
    backend$probe_b64, "Nb20OjIsPjYdc/VybIo3Uv6BQ0KZsg23Q75LkRPoVaQ="
  )
  expect_identical(backend$digest_len, 32L)
  # Structural: the public SHA-512/256 entry point names only the Rust lane.
  body_txt <- paste(deparse(body(bh_sha512_256)), collapse = " ")
  expect_true(grepl(".bh_rust", body_txt, fixed = TRUE))
  expect_false(grepl("C_digest", body_txt, fixed = TRUE))
  # The C core is still compiled (plain SHA-512/streams remain), but the
  # sha512-256 ALGORITHM NUMBER is no longer passed to C_digest anywhere.
  calls_txt <- paste(deparse(bh_sha512_256), deparse(bh_sha512_256_b64),
                     collapse = " ")
  expect_false(grepl("sha512-256\"", calls_txt) & grepl("C_digest", calls_txt))
})

test_that("malformed inputs keep the existing error conditions (API preserved)", {
  expect_error(bh_sha512_256("not raw"), "must be a raw vector", fixed = TRUE)
  expect_error(bh_sha512_256(NULL), "must be a raw vector", fixed = TRUE)
  expect_error(bh_sha512_256(as.raw(65), encoding = "base32"), "should be one of")
  expect_error(bh_sha512_256(as.raw(65), encoding = c("hex", "b64")), "arg")
  expect_identical(nchar(bh_sha512_256(as.raw(c(65, 66)), encoding = "b64")), 44L)
  # Calling the extendr routine directly with a non-raw value must surface a
  # native error CONDITION (structured Rust Err/conversion failure), not a value.
  sym <- get(".bh_rust", envir = asNamespace("FAIRbioHeadersTools"))$digest_sha512_256_b64
  expect_error(.Call(sym, "abc"))
  expect_error(.Call(sym, 42L))
})

test_that("ownership: repeated calls, GC and long vectors stay healthy", {
  bytes <- as.raw(rep_len(c(0x00, 0x41, 0xff), 50000L))
  first <- bh_sha512_256(bytes, "hex")
  for (i in 1:200) {
    invisible(bh_sha512_256(as.raw(i), "b64"))
  }
  gc()
  expect_identical(bh_sha512_256(bytes, "hex"), first)
  # zero-length and huge-length boundary of the raw API
  expect_identical(
    bh_sha512_256(raw(0), "hex"),
    "c672b8d1ef56ed28ab87c3622c5114069bdd3ad7b8f9737498d0c01ecef0967a"
  )
  expect_identical(bh_digest_bytes("sha512-256"), 32L)
})

test_that("supplemental differential: Rust lane agrees with the retained C core", {
  # Differential only (native-language CI rule): the PRIMARY acceptance is the
  # openssl-anchored vectors above. The C implementation remains compiled for
  # plain SHA-512 and streams, which lets this comparison run.
  set.seed(28)
  ns <- asNamespace("FAIRbioHeadersTools")
  c_digest <- get("C_digest", envir = ns)          # registered routine object
  algo_num <- get(".bh_algo_number", envir = ns)
  for (i in 1:20) {
    n <- sample(c(0L, 1L, 2L, 17L, 63L, 64L, 65L, 1000L, 9999L), 1)
    b <- as.raw(sample(0:255L, n, replace = TRUE))
    c_val <- .Call(c_digest, b, algo_num("sha512-256"), "hex")
    expect_identical(bh_sha512_256(b, "hex"), c_val, info = paste("len", n))
  }
})

test_that("vendored Rust sources carry exact provenance (source-tree guard)", {
  root <- test_path("..", "..", "src", "rust")
  skip_if_not(dir.exists(root), "src/rust not reachable from this test root")
  prov <- jsonlite::fromJSON(file.path(root, "PROVENANCE-RUST.json"))
  archive <- file.path(root, "vendor.tar.xz")
  expect_true(file.exists(archive))
  expect_identical(
    unname(digest::digest(archive, algo = "sha256", file = TRUE)),
    prov$registry$vendor_archive_sha256
  )
  expect_identical(
    unname(digest::digest(file.path(root, "Cargo.lock"), algo = "sha256", file = TRUE)),
    prov$registry$cargo_lock_sha256
  )
  expect_identical(prov$engine$tag, "core-v0.4.0")
  expect_identical(prov$registry$extendr_api, "0.9.0")
  # the vendored engine sources carry the exact digests the provenance records
  rows <- prov$engine$files
  for (i in seq_len(nrow(rows))) {
    f <- file.path(root, "engine", rows$file[i])
    expect_true(file.exists(f))
    expect_identical(unname(digest::digest(f, algo = "sha256", file = TRUE)), rows$sha256[i],
                     info = rows$file[i])
  }
})
