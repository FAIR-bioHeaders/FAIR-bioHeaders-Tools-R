# Tools-R #28 slice 4: the release-tag FORM is the engine's (selection::is_release,
# op 7). Every expectation here is lifted verbatim from the pre-migration
# characterization of bh_select (504 citation x schemaVersion x draft cases),
# including the trailing-slash asymmetry and the NUL-byte outcomes.

tag <- "v0.6.0"
w3 <- "https://w3id.org/fair-bioheaders/"
rw <- "https://raw.githubusercontent.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/"

test_that("op 7: engine release-form battery", {
  ir <- function(s) .bh_rust$is_release(charToRaw(enc2utf8(s)))
  expect_true(ir("v0.6.0"))
  expect_true(ir("v10.0.110"))
  expect_false(ir("v1.2"))
  expect_false(ir("v1.2.3.4"))
  expect_false(ir("V1.2.3"))
  expect_false(ir("v1.2.3x"))
  expect_false(ir("main"))
  expect_false(ir(""))
  expect_false(ir("v١.٢.٣"))                     # Arabic-Indic digits: not ASCII
  expect_false(ir(paste0("v0.6.0", rawToChar(as.raw(0L)), "x")))
  expect_false(ir("v-1.2.3"))
})

test_that(".bh_release_form guards mirror the old regex call sites", {
  expect_false(.bh_release_form(NA_character_))
  expect_false(.bh_release_form(NA))
  expect_false(.bh_release_form(c("v0.6.0", "v0.6.0")))
  expect_false(.bh_release_form(42))
  expect_false(.bh_release_form(NULL))
  expect_true(.bh_release_form("v0.5.0"))
})

test_that("bh_select verdicts match the recorded baseline exactly", {
  sel <- function(v, sv = NULL, draft = FALSE) bh_select(v, schema_version = sv, draft = draft)
  # V1/V2/V3 accepted shapes
  s <- sel(paste0(rw, "main/fhr.json"))
  expect_identical(c(s$rule, s$status, s$release), c("V1", "released", "v0.6.0"))
  s <- sel(paste0(rw, tag, "/fhr.json"))
  expect_identical(c(s$rule, s$status, s$release), c("V2", "released", "v0.6.0"))
  s <- sel(paste0(w3, "fhr/", tag))
  expect_identical(c(s$rule, s$status), c("V3", "released"))
  # w3id trailing slash accepted; raw-URL trailing slash falls to V5
  s <- sel(paste0(w3, "fhr/", tag, "/"))
  expect_identical(c(s$rule, s$status, s$release), c("V3", "released", "v0.6.0"))
  s <- sel(paste0(rw, tag, "/fhr.json/"))
  expect_identical(c(s$rule, s$status), c("V5", "released"))
  # remainders that are not release forms never reach the registry
  for (bad in paste0(w3, "fhr/", c("//", paste0(tag, "//"), paste0(tag, "/x"), "v1.2",
                     "v1.2.3.4", "V1.2.3", "v١.٢.٣"))) {
    s <- sel(bad)
    expect_identical(c(s$rule, s$status), c("V5", "released"), info = bad)
  }
  # well-formed but unknown/later releases are V4 unsupported
  for (unk in c("v9.9.9", "v0.8.0")) {
    s <- sel(paste0(w3, "fhr/", unk))
    expect_identical(c(s$rule, s$status), c("V4", "unsupported"), info = unk)
  }
  # slashy raw refs stay V4 (never V5), per the documented refs/heads rule
  s <- sel(paste0(rw, "refs/heads/main/fhr.json"))
  expect_identical(c(s$rule, s$status), c("V4", "unsupported"))
  s <- sel(paste0(rw, "a/", tag, "/fhr.json"))
  expect_identical(c(s$rule, s$status), c("V4", "unsupported"))
  # FHT citations: never released here; V5 fallback (the V7 draft lane is
  # covered by the existing draft suites)
  s <- sel("https://w3id.org/fair-bioheaders/fht/v0.7.0")
  expect_identical(c(s$rule, s$header_type), c("V5", "FHR"))
  s <- sel(paste0("https://raw.githubusercontent.com/FAIR-bioHeaders/",
                  "FAIR-bioHeaders-Specification/main/fht.json"))
  expect_identical(c(s$rule, s$status), c("V5", "released"))
  # NUL-byte citations keep the baseline outcomes (V5 w3id / V4 raw)
  nul <- rawToChar(as.raw(0L))
  s <- sel(paste0(w3, "fhr/", tag, nul, "junk"))
  expect_identical(c(s$rule, s$status), c("V5", "released"))
  s <- sel(paste0(rw, tag, nul, "x/fhr.json"))
  expect_identical(c(s$rule, s$status), c("V4", "unsupported"))
})

test_that("the engine no longer trusts any R-side release grammar", {
  # namespace integrity: the migrated modules contain no digit-class grammar
  for (fn in c(".bh_release_form", ".bh_citation_release", "bh_select")) {
    src <- paste(deparse(get(fn, envir = asNamespace("FAIRbioHeadersTools"))),
                 collapse = "\n")
    expect_false(grepl("[0-9]", src, fixed = TRUE), info = fn)
  }
  # and the retired grammar helper is really gone
  expect_false(exists(".bh_release_url_re", envir = asNamespace("FAIRbioHeadersTools"),
                     inherits = FALSE))
  expect_false(exists(".bh_release_tag_re", envir = asNamespace("FAIRbioHeadersTools"),
                     inherits = FALSE))
})

test_that("FHGM K1 citation classification matches the baseline shapes", {
  ci <- get(".bh_fhgm_carrier_issue", envir = asNamespace("FAIRbioHeadersTools"))
  ok <- list(schema = paste0(w3, "fhgff3/", tag, "/"), schemaVersion = "1.2")
  expect_equal(ci(ok), character())
  rawok <- list(schema = paste0("https://raw.githubusercontent.com/FAIR-bioHeaders/",
    "FHR-Specification/v0.5.0/fhgff3.json"), schemaVersion = "1.1")
  expect_equal(ci(rawok), character())
  slashraw <- rawok; slashraw$schema <- paste0(slashraw$schema, "/")
  expect_match(ci(slashraw), "no registered FHGFF3 release answers", fixed = FALSE)
  pair <- list(schema = paste0(w3, "fhgff3/v0.5.0"), schemaVersion = "1.2")
  expect_match(paste(ci(pair), collapse = " "), "citation-version pair")
})

test_that("repeated op-7 calls are stable (no shared state, GC-safe)", {
  res <- replicate(40L, .bh_release_form(tag))
  expect_true(all(res))
  invisible(gc())
  expect_true(.bh_release_form(tag))
})
