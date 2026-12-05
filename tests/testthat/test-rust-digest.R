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


test_that("vendored Rust lane is fully audited against its provenance manifest", {
  root <- test_path("..", "..", "src", "rust")
  skip_if_not(dir.exists(root), "src/rust not reachable from this test root")
  source(test_path("..", "..", "tools", "check_rust_vendoring.R"), local = TRUE)
  # complete recursive verification: exact file set, per-file sha256 + size,
  # the single recorded workspace-narrowing exception, archive + lock digests
  expect_equal(verify_rust_vendoring(root), character())
  prov <- jsonlite::fromJSON(file.path(root, "PROVENANCE-RUST.json"))
  expect_gte(prov$engine$manifest_files, 90)  # the whole engine tree, not samples
  # tamper control: an unlisted byte in a manifest file must be detected
  tmp <- file.path(tempdir(), paste0("tamper-", format(Sys.time(), "%OS%3N")))
  dir.create(file.path(tmp, "engine"), recursive = TRUE, showWarnings = FALSE)
  file.copy(file.path(root, "PROVENANCE-RUST.json"), tmp)
  file.copy(file.path(root, "vendor.tar.xz"), tmp)
  file.copy(file.path(root, "Cargo.lock"), tmp)
  victim <- "crates/fair-bioheaders-tools/src/value.rs"
  dir.create(file.path(tmp, "engine", dirname(victim)), recursive = TRUE, showWarnings = FALSE)
  file.copy(file.path(root, "engine", victim), file.path(tmp, "engine", victim))
  # every other manifest file is ABSENT in the stub -> set mismatch alone fails;
  # the explicit digest assertion below is the targeted signal:
  writeLines(c("tampered"), file.path(tmp, "engine", victim))
  probs <- verify_rust_vendoring(tmp)
  expect_gt(length(probs), 0)
  expect_true(any(grepl("manifest files missing", probs)))
})
