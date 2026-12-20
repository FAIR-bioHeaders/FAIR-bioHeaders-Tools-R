# Tools-R #28 slice 2: R4/R5 checksum semantics moved from R-side regexes to
# the vendored engine's checksum.rs (extendr ops 4/5). Every expectation below
# is the BASELINE behaviour recorded from origin/main BEFORE the migration
# (see the #28 characterization receipt): the point of this file is that the
# delegation changes NOTHING observable.

b0 <- paste0(strrep("A", 43), "=") # canonical: 43 allowed chars + padding

variants <- list(
  plain           = list(ok = TRUE,  value = b0),
  double_space    = list(ok = TRUE,  value = b0),
  no_space        = list(ok = FALSE, why = "R5: the checksum line holds more than the value: AAAAA"),
  dq_match        = list(ok = TRUE,  value = b0),
  sq_match        = list(ok = TRUE,  value = b0),
  # MISMATCHED quotes: engine-strict rejects (grammar-faithful ABNF); shipped
  # behaviour accepted them, so the legacy carve-out must keep doing exactly
  # that until the owning contract says otherwise.
  mismatch_dq_sq  = list(ok = TRUE,  value = b0),
  mismatch_sq_dq  = list(ok = TRUE,  value = b0),
  tab_sep         = list(ok = FALSE, why = "R5: the checksum line holds more than the value: \tAAAAA"),
  trail_spaces    = list(ok = TRUE,  value = b0),
  trail_tab       = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  AAAAA"),
  comment         = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  AAAAA"),
  tag             = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  !!str"),
  after_quote     = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  \"AAAAA"),
  nested_indent   = list(ok = FALSE, why = "R2: 0 root-level checksum line(s)"),
  noncanonical42  = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  AAAAA"),
  short43         = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  AAAAA"),
  long45          = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  AAAAA"),
  empty_quoted    = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  \"\""),
  utf8_value      = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  é"),
  extra_after     = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  'AAAAA"),
  quoted_inner_ws = list(ok = FALSE, why = "R5: the checksum line holds more than the value:  ' AAAAA")
)

variant_lines <- list(
  plain           = paste0(";~checksum: ", b0),
  double_space    = paste0(";~checksum:  ", b0),
  no_space        = paste0(";~checksum:", b0),
  dq_match        = paste0(";~checksum: \"", b0, "\""),
  sq_match        = paste0(";~checksum: '", b0, "'"),
  mismatch_dq_sq  = paste0(";~checksum: \"", b0, "'"),
  mismatch_sq_dq  = paste0(";~checksum: '", b0, "\""),
  tab_sep         = paste0(";~checksum:\t", b0),
  trail_spaces    = paste0(";~checksum: ", b0, "   "),
  trail_tab       = paste0(";~checksum: ", b0, "\t"),
  comment         = paste0(";~checksum: ", b0, " # x"),
  tag             = paste0(";~checksum: !!str ", b0),
  after_quote     = paste0(";~checksum: \"", b0, "\"x"),
  nested_indent   = paste0(";~  checksum: ", b0),
  noncanonical42  = paste0(";~checksum: ", strrep("A", 42), "B="),
  short43         = paste0(";~checksum: ", strrep("A", 43)),
  long45          = paste0(";~checksum: ", b0, "A"),
  empty_quoted    = paste0(";~checksum: \"\""),
  utf8_value      = paste0(";~checksum: ", strrep("é", 21), "="),
  extra_after     = paste0(";~checksum: '", b0, "' 'x'"),
  quoted_inner_ws = paste0(";~checksum: ' ", b0, " '")
)

frame_of <- function(lines) {
  b <- charToRaw(paste0(paste0(lines, collapse = "\n"), "\n>s1\nACGT\n"))
  .bh_frame(b, "fasta", complete = TRUE)
}

test_that("R5 checksum-line acceptance and rejection match the pre-migration baseline", {
  for (nm in names(variants)) {
    fr <- frame_of(c(";~genome: g", variant_lines[[nm]]))
    fc <- .bh_find_checksum(fr)
    exp <- variants[[nm]]
    expect_identical(fc$ok, exp$ok, info = nm)
    if (exp$ok) {
      expect_identical(fc$value, exp$value, info = nm)
      expect_identical(fc$why, character(), info = nm)
    } else {
      expect_length(fc$why, 1L)
      expect_true(startsWith(fc$why[[1]], exp$why), info = nm)
    }
  }
})

test_that("the engine itself answers the shape: ops 4/5 are the decision point", {
  expect_true(.bh_rust$canonical_b64(charToRaw(b0)))
  expect_false(.bh_rust$canonical_b64(charToRaw(paste0(strrep("A", 42), "B="))))
  expect_false(.bh_rust$canonical_b64(charToRaw(strrep("A", 43))))        # no padding
  expect_false(.bh_rust$canonical_b64(charToRaw(paste0(b0, "="))))        # too long
  expect_false(.bh_rust$canonical_b64(charToRaw(paste0(" ", b0))))        # leading space
  expect_false(.bh_rust$canonical_b64(charToRaw("")))                     # empty
  expect_false(.bh_rust$canonical_b64(charToRaw(paste0(strrep("é", 21), "="))))

  strict <- function(line) .bh_rust$checksum_line_strict(charToRaw(enc2utf8(line)))
  expect_true(strict(paste0("checksum: ", b0)))
  expect_true(strict(paste0("  checksum: ", b0)))                         # root indent
  expect_true(strict(paste0("checksum: \"", b0, "\"")))
  expect_true(strict(paste0("checksum: '", b0, "'   ")))                   # trailing spaces
  expect_false(strict(paste0("checksum:", b0)))                            # needs 1+ space
  expect_false(strict(paste0("checksum:\t", b0)))                          # tabs rejected
  expect_false(strict(paste0("checksum: '", b0, "\"")))                    # mismatched pair
  expect_false(strict(paste0("checksum: \"", b0, "'")))
  expect_false(strict(paste0("checksum: ", b0, " # x")))
  expect_false(strict(paste0("checksum: !!str ", b0)))
})

test_that("the mismatched-quote carve-out carries no alphabet of its own", {
  # Requote probe: mismatched pair -> engine decides the paired variant.
  expect_true(.bh_legacy_mismatched_quote(paste0("checksum: \"", b0, "'")))
  expect_true(.bh_legacy_mismatched_quote(paste0("checksum: '", b0, "\"  ")))
  # Paired quotes are NOT the carve-out's business (the strict call decided).
  expect_false(.bh_legacy_mismatched_quote(paste0("checksum: \"", b0, "\"")))
  # Non-canonical inside quotes stays rejected after requoting.
  expect_false(.bh_legacy_mismatched_quote(paste0("checksum: \"", strrep("A", 42), "B'")))
  # No leading quote at all.
  expect_false(.bh_legacy_mismatched_quote(paste0("checksum: ", b0)))
  expect_false(.bh_legacy_mismatched_quote("checksum: x"))
})

test_that("R4 record checks keep the baseline shape, locations and NA policy", {
  rec <- function(cs1) list(checksum = cs1, derivedFrom = list())
  expect_equal(.bh_canonical_checksums(rec(b0)), character())
  expect_equal(.bh_canonical_checksums(rec(NA_character_)),
               "R4: /checksum is not canonical SHA-512/256 base64")
  expect_equal(.bh_canonical_checksums(rec("")),
               "R4: /checksum is not canonical SHA-512/256 base64")
  expect_equal(.bh_canonical_checksums(rec(NULL)), character())   # not character: skipped
  expect_equal(.bh_canonical_checksums(rec(42)), character())
  expect_equal(.bh_canonical_checksums(rec(c(b0, b0))), character())
  expect_equal(.bh_canonical_checksums(rec(character(0))), character())
  parent_na <- list(checksum = b0,
                    derivedFrom = list(list(checksum = NA_character_)))
  expect_equal(.bh_canonical_checksums(parent_na),
               "R4: /derivedFrom/0/checksum is not canonical SHA-512/256 base64")
})

test_that("unknown dispatcher indices still fail closed", {
  disp <- get("C_bh_extendr", envir = asNamespace("FAIRbioHeadersTools"))
  expect_error(.Call(disp, 99L, raw(0)), "unknown extendr routine index")
})

test_that("repeated predicate calls are stable (no shared state, GC-safe)", {
  line <- paste0("checksum: ", b0)
  res <- replicate(50L, {
    .bh_rust$checksum_line_strict(charToRaw(enc2utf8(line))) &&
      .bh_rust$canonical_b64(charToRaw(b0))
  })
  expect_true(all(res))
  invisible(gc())
  expect_true(.bh_rust$checksum_line_strict(charToRaw(enc2utf8(line))))
})
