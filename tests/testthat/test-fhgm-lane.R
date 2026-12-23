# The FHGM draft lane: a type that is not a header type, validated on the suite FHGM
# publishes for it. Expectations come from that suite's own manifest, which records four
# independent layers per vector; this package compares the layers it can actually evaluate
# and names the rules it cannot.
#
# The three controls at the bottom of this file are the reason the run means something:
# a byte moved inside checksum coverage, a recorded pin zeroed, and a model checker made
# to accept everything. Each one turns a labelled draft run red. If any of them goes green,
# the acceptance evidence above is not being checked, it is being asserted.

.fhgm <- NULL
.bh_fhgm_path <- function(rel) file.path(.bh_fhgm_suite_dir(), rel)

.fhgm_run <- function() {
  if (is.null(.bhc$fhgm)) .bhc$fhgm <<- suppressWarnings(bh_draft_fhgm_vectors())
  .bhc$fhgm
}

test_that("the FHGM draft vectors are vendored with their own provenance and count", {
  pinned <- FAIRbioHeadersTools:::.bh_vendored()$draft_fhgm_vectors
  expect_equal(pinned$vectors, 92L)
  expect_match(pinned$manifest_sha256, "^[0-9a-f]{64}$")
  expect_match(pinned$commit, "^[0-9a-f]{40}$")
  expect_equal(pinned$files, 81L)
  expect_equal(pinned$examples, 30L)
  dir <- .bh_fhgm_suite_dir()
  expect_identical(.bh_sha256_hex(.bh_read_all(file.path(dir, "manifest.json"))),
    pinned$manifest_sha256
  )
  # every per-vector file the manifest cites is present, including the ones that live in
  # the examples tree rather than the suite directory
  man <- jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = FALSE)
  cited <- vapply(man$vectors, function(v) normalizePath(
    file.path(dir, v$file), mustWork = FALSE
  ), "")
  expect_equal(sum(file.exists(cited)), 92L)
  # the generator and checker scripts stay upstream; the data does not
  expect_false(any(grepl("[.]py$", list.files(dir, recursive = TRUE))))
  # and the record contract the lane validates against is the pinned draft, not a copy
  pins <- bh_draft_pins()
  row <- pins[pins$header_type == "FHGM", ]
  expect_true(isTRUE(row$digest_ok))
  expect_equal(row$bytes, 11522L)
})

test_that("base and checksum layers agree with the suite on every vector", {
  y <- .fhgm_run()
  expect_equal(y$vectors, 92L)
  expect_equal(sum(y$results$got_base == y$results$expected_base), 92L)
  expect_equal(sum(y$results$got_checksum == y$results$expected_checksum), 92L)
  expect_equal(y$failures, 0L)
  cat(paste0(
    "FHGM draft suite: ", nrow(y$results), " vectors | base ",
    sum(y$results$got_base == y$results$expected_base), "/92 | checksum ",
    sum(y$results$got_checksum == y$results$expected_checksum), "/92 | model layer ",
    "compared and agreeing ", sum(y$results$status == "pass"),
    " | not-run with named rules ", sum(y$results$status == "not-run"), "\n"
  ))
})

test_that("a vector whose model verdict needs a checker rule is not-run, never passed", {
  y <- .fhgm_run()
  nr <- y$results[y$results$status == "not-run", ]
  expect_equal(nrow(nr), 56L)
  expect_true(all(nzchar(nr$reason)))
  expect_true(all(grepl("outside the comparable model scope", nr$reason, fixed = TRUE)))
  expect_equal(sum(grepl("(^|[+])B1([+]|$)", nr$rule_gaps)), 4L)
  # and each such vector names at least one rule outside this package's model layer
  expect_true(all(nzchar(nr$rule_gaps)))
  # and no not-run row is here because the suite omitted its label: that case is reported,
  # never counted as in-scope (see vectorsNotRunUnlabelled in tools/acceptance_fhgm.R)
  expect_equal(sum(!nzchar(nr$rules)), 0L)
  # the pass column is not carrying acceptances only: 30 of the 36 compared
  # vectors are expected rejections, and this package rejects them
  cmp <- y$results[y$results$status == "pass", ]
  expect_equal(nrow(cmp), 36L)
  expect_equal(sum(cmp$expected_model == "reject"), 30L)
  expect_equal(sum(cmp$expected_model == "pass"), 6L)
  expect_true(all(cmp$got_model == cmp$expected_model))
})

test_that("an FHGFF3 1.1 header transports records; a 1.0 header cannot", {
  good <- .bh_fhgm_path("vectors/valid/both-reference-forms.fhgff3.gff3")
  m <- suppressWarnings(bh_fhgm_models(good, draft = "FHGM"))
  expect_true(m$present)
  expect_equal(m$count, 2L)
  expect_true(all(c("modelId", "featureId", "reference") %in% names(m$records[[1]])))
  v <- suppressWarnings(bh_validate_fhgm(good))
  expect_equal(v$n_records, 2L)
  expect_true(v$all_valid)
  expect_match(v$contract$sha256, "^[0-9a-f]{64}$")
  expect_match(v$contract$commit, "^[0-9a-f]{40}$")

  bad <- .bh_fhgm_path("vectors/invalid/record-unknown-key.fhgff3.gff3")
  v2 <- suppressWarnings(bh_validate_fhgm(bad))
  expect_false(v2$all_valid)
  expect_match(v2$records$errors[[1]], "unexpected|closed|additionalProperties|rejected")

  # the draft notice fires on every use of the lane, and never without it
  warns <- character()
  withCallingHandlers(
    suppressWarnings(bh_validate_fhgm(good)),
    bh_warning = function(w) {
      warns <<- c(warns, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  warns2 <- character()
  withCallingHandlers(
    {
      withr::with_options(list(bh.draft_lane = FALSE), {
        bh_read(good, format = "fhgff3")
      })
    },
    bh_warning = function(w) {
      warns2 <<- c(warns2, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  # reading the file as plain FHGFF3, with the lane closed, says nothing about drafts
  expect_equal(length(grep("FHGM", warns2)), 0L)
  # and bh_validate_fhgm always uses the lane, so it always says it
  warns3 <- character()
  withCallingHandlers(
    bh_validate_fhgm(good),
    bh_warning = function(w) {
      warns3 <<- c(warns3, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  expect_match(paste(warns3, collapse = " | "), "unreleased draft")
})

test_that("B1 carrier selection refuses raw main and accepts recognised pairs", {
  # The November 18 pin labelled raw-main K1. The current owning manifest labels the
  # prerequisite B1 and does not award a model comparison. Keep the historical wrapper
  # diagnostic stable; the suite classifies the boundary separately.
  row <- .fhgm_run()$results[.fhgm_run()$results$id == "carrier-cites-raw-main", ]
  expect_identical(row$status, "not-run")
  expect_identical(row$rule_gaps, "B1")
  rej <- suppressWarnings(bh_validate_fhgm(
    .bh_fhgm_path("vectors/invalid/carrier-cites-raw-main.fhgff3.gff3")
  ))
  expect_false(rej$all_valid)
  expect_match(paste(rej$records$errors, collapse = " "), "K1: the carrier cites")
  # and the two dual-base forms the manifest's K1 text recognises must NOT be refused:
  # a v0.6.0 citation stating 1.1, and a raw tag URL under the historical
  # FHR-Specification repository name (reject -> accept flips sealed at FHGM#29)
  for (id in c("v0.6.0-citation-stating-1.1", "fhr-specification-alias-v0.6.0")) {
    v <- suppressWarnings(bh_validate_fhgm(
      .bh_fhgm_path(paste0("vectors/valid/", id, ".fhgff3.gff3"))
    ))
    expect_true(v$all_valid, info = id)
  }
})

test_that("K1 carrier identity is decided by the one shared citation grammar, slash included", {
  # red-first at 2a6343f: K1 refused `https://w3id.org/fair-bioheaders/fhgff3/v0.6.0/` -
  # a spelling the selection layer of this same package has always accepted
  # (.bh_w3id_re) and that the checker's own base registry explicitly registers
  # (FHGM-Specification development/model/base-schemas.json: "the release's w3id URL
  # with and without the trailing slash, and its raw tag URL under both repository
  # names"). K1 now consumes .bh_release_url_re() - one definition, no discipline-kept
  # pair of regexes - and this test pins the cross-layer agreement in both directions.
  base <- rawToChar(.bh_read_all(.bh_fhgm_path("vectors/valid/both-reference-forms.fhgff3.gff3")))
  cited <- "https://w3id.org/fair-bioheaders/fhgff3/v0.5.0"
  variant <- function(url, sv = NULL) {
    txt <- sub(cited, url, base, fixed = TRUE)
    if (!is.null(sv)) {
      txt <- sub("schemaVersion:[^\n]*", paste0("schemaVersion: ", sv), txt)
    }
    # the swap landed, unless this IS the base's own citation (a legitimate variant)
    if (!identical(url, cited)) expect_false(identical(txt, base))
    p <- tempfile(fileext = ".fhgff3.gff3")
    writeLines(strsplit(txt, "\n", fixed = TRUE)[[1L]], p)
    p
  }
  # the eight spellings base-schemas.json registers for the two usable bases
  registered <- c(
    paste0("https://w3id.org/fair-bioheaders/fhgff3/v0.5.0", c("", "/")),
    paste0("https://raw.githubusercontent.com/FAIR-bioHeaders/",
      c("FAIR-bioHeaders-Specification", "FHR-Specification"),
      "/v0.5.0/fhgff3.json"),
    paste0("https://w3id.org/fair-bioheaders/fhgff3/v0.6.0", c("", "/")),
    paste0("https://raw.githubusercontent.com/FAIR-bioHeaders/",
      c("FAIR-bioHeaders-Specification", "FHR-Specification"),
      "/v0.6.0/fhgff3.json")
  )
  for (u in registered) {
    v <- suppressWarnings(bh_validate_fhgm(variant(u)))
    expect_true(v$all_valid, info = u)
    sel <- bh_select(u)
    expect_equal(sel$header_type, "FHGFF3", info = u)
    expect_equal(sel$release, if (grepl("v0\\.5\\.0", u)) "v0.5.0" else "v0.6.0",
      info = u
    )
  }
  # and every spelling NEITHER layer admits is refused by BOTH of them, in step:
  # the raw tag with a trailing slash is not in base-schemas.json's list and does not
  # match .bh_raw_re either - K1 must refuse it, AND selection must not read it as an
  # FHGFF3 citation at all (measured: it falls through to V5 as an unknown URL routed
  # to the current FHR, which is exactly "no release named here"). For the superseded
  # v0.4.0 the two layers answer DIFFERENT questions and both answers are asserted:
  # selection resolves the real released 1.0 contract for that URL (V3, schema_version
  # 1.0 - a contract does exist), while K1 refuses the v0.4.0+1.1 transport pairing.
  # This is agreement about the pairing, not a claim of universal layer identity: raw
  # main is the documented deliberate divergence (selection V1 answers "which bytes
  # validate this header"; K1 answers "may FHGM transport bind to this citation"), and
  # the assertion below pins even that so neither layer can drift silently.
  refused_by_both <- c(
    "https://raw.githubusercontent.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/v0.5.0/fhgff3.json/",
    "https://raw.githubusercontent.com/FAIR-bioHeaders/FHR-Specification/v0.6.0/fhgff3.json/"
  )
  for (u in refused_by_both) {
    v <- suppressWarnings(bh_validate_fhgm(variant(u)))
    expect_false(v$all_valid, info = u)
    expect_match(paste(v$records$errors, collapse = " "), "K1: the carrier", info = u)
    sel <- bh_select(u)
    expect_false(identical(sel$header_type, "FHGFF3"), info = u)
    expect_equal(sel$rule, "V5", info = u) # unreadable as a release citation -> V5 FHR
  }
  # superseded v0.4.0: selection names the 1.0 contract that release actually carries;
  # K1 refuses the transport pairing. Both outcomes asserted, divergence owned.
  v40 <- suppressWarnings(bh_validate_fhgm(
    variant("https://w3id.org/fair-bioheaders/fhgff3/v0.4.0/")
  ))
  expect_false(v40$all_valid)
  expect_match(paste(v40$records$errors, collapse = " "), "citation-version pair")
  sel40 <- bh_select("https://w3id.org/fair-bioheaders/fhgff3/v0.4.0/")
  expect_equal(sel40$rule, "V3")
  expect_equal(sel40$header_type, "FHGFF3")
  expect_equal(sel40$release, "v0.4.0")
  expect_equal(sel40$schema_version, "1.0")
  # raw main: the intended domain split, pinned in both directions
  vrm <- suppressWarnings(bh_validate_fhgm(.bh_fhgm_path(
    "vectors/invalid/carrier-cites-raw-main.fhgff3.gff3"
  )))
  expect_false(vrm$all_valid)
  selrm <- bh_select(
    "https://raw.githubusercontent.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/main/fhgff3.json"
  )
  expect_equal(selrm$rule, "V1") # selection answers the released-header question
  expect_equal(selrm$header_type, "FHGFF3")
  # the probe of the shared grammar directly: same verdicts from both layers
  # (slice 4 rewired the shared definition to .bh_citation_release, whose
  # release FORM is the engine's op 7; the shapes asserted here are exactly
  # the ones the previous pattern-pair probe pinned)
  cr <- function(url) FAIRbioHeadersTools:::.bh_citation_release(
    FAIRbioHeadersTools:::.bh_release_w3id_re("fhgff3"),
    FAIRbioHeadersTools:::.bh_tagged_raw_re("fhgff3"), url)
  expect_equal(cr("https://w3id.org/fair-bioheaders/fhgff3/v0.6.0/"), "v0.6.0")
  expect_equal(cr("https://w3id.org/fair-bioheaders/fhgff3/v0.6.0"), "v0.6.0")
  expect_true(is.na(cr("https://raw.githubusercontent.com/FAIR-bioHeaders/FHR-Specification/v0.6.0/fhgff3.json/")))
  expect_equal(cr("https://raw.githubusercontent.com/FAIR-bioHeaders/FHR-Specification/v0.6.0/fhgff3.json"), "v0.6.0")
  expect_equal(cr("https://w3id.org/fair-bioheaders/fhgff3/v0.5.0/"), "v0.5.0")
  expect_true(is.na(cr("https://w3id.org/fair-bioheaders/fhgff3/main")))
})

test_that("an empty transport array is a rule-K1 violation, not a vacuous pass", {
  p <- .bh_fhgm_path("vectors/invalid/empty-model-array.fhgff3.gff3")
  v <- suppressWarnings(bh_validate_fhgm(p))
  expect_true(v$present)
  expect_equal(v$n_records, 0L)
  expect_false(v$all_valid)
  expect_match(paste(v$warnings, collapse = " | "), "K1")
})

test_that("a stale file is reported as stale by the checksum layer, separately from model", {
  p <- .bh_fhgm_path("vectors/invalid/tampered-record-bytes.fhgff3.gff3")
  y <- .fhgm_run()
  row <- y$results[y$results$id == "tampered-record-bytes", ]
  expect_equal(row$expected_checksum, "stale")
  expect_equal(row$got_checksum, "stale")
  # the records themselves still have valid shapes: the failure is integrity, not structure,
  # and that is exactly the separation rule B1 states
  v <- suppressWarnings(bh_validate_fhgm(p))
  expect_true(v$all_valid)
  expect_false(bh_verify(p, format = "fhgff3"))
})

test_that("an FHGFF3 1.0 header cannot carry the extension at all", {
  p <- .bh_fhgm_path("vectors/invalid/transport-1-0-extension.fhgff3.gff3")
  # base layer: the released 1.0 contract rejects an unknown key
  base <- bh_validate(p)
  expect_false(base$valid)
  v <- suppressWarnings(bh_validate_fhgm(p))
  expect_false(v$all_valid)
  expect_match(paste(v$records$errors, collapse = " "), "R15|1.0")
})

test_that("a suite path that is named is the suite that runs, or nothing runs", {
  bogus <- file.path(tempdir(), "bh-no-fhgm-suite-here")
  dir.create(bogus, showWarnings = FALSE)
  withr::with_options(list(bh.fhgm_dir = bogus), {
    expect_error(.bh_fhgm_suite_dir(), "holds no manifest.json",
      class = "bh_conformance"
    )
    expect_error(bh_draft_fhgm_vectors(), "holds no manifest.json",
      class = "bh_conformance"
    )
  })
  # named and right -> that path is used
  real <- .bh_fhgm_suite_dir()
  expect_equal(withr::with_options(list(bh.fhgm_dir = real), .bh_fhgm_suite_dir()), real)
  # nothing named -> the vendored copy is found
  expect_true(nzchar(.bh_fhgm_suite_dir()))
  expect_error(.bh_search("definitely-not-here", "FHGM development suite"), "Looked in",
    class = "bh_conformance"
  )
})

test_that("a case-mangled suite path fails where the filesystem is case-sensitive", {
  # A positive control for the control above, measured rather than assumed: APFS resolves
  # a case-mangled path, ext4 does not. On the case-insensitive leg this test asserts the
  # filesystem really is the thing rescuing the path - it does not skip, so a macOS green
  # cannot be mistaken for the guard having passed.
  real <- .bh_fhgm_suite_dir()
  probe <- file.path(tempdir(), paste0("bhcase", as.integer(Sys.time()), sample.int(999L, 1L)))
  dir.create(probe, showWarnings = FALSE, recursive = TRUE)
  on.exit(unlink(probe, recursive = TRUE), add = TRUE)
  writeLines("x", file.path(probe, "probe.txt"))
  case_sensitive <- !file.exists(file.path(probe, "PROBE.txt"))
  # mangle the suite directory's own name, not some other component of the path
  mangled <- file.path(dirname(real), toupper(basename(real)))
  expect_false(identical(mangled, real))
  if (case_sensitive) {
    cat(paste0(
      "case-sensitivity control: this filesystem is case-sensitive, so '", mangled,
      "' must not resolve, and the named-path guard is asserted here\n"
    ))
    withr::with_options(list(bh.fhgm_dir = mangled), {
      expect_error(.bh_fhgm_suite_dir(), "holds no manifest.json",
        class = "bh_conformance"
      )
    })
  } else {
    # the trap, named: on this filesystem the mangled path resolves to the real suite, so
    # this leg cannot prove the guard and says so in the test output instead of a skip
    cat(paste0(
      "case-sensitivity control: this filesystem is case-insensitive, so '", mangled,
      "' resolves to the real suite. The guard is proven on the case-sensitive (Linux) ",
      "CI leg, not here.\n"
    ))
    expect_true(file.exists(file.path(mangled, "manifest.json")))
  }
})

test_that("the run refuses to report when the recorded suite pin no longer matches", {
  prov <- FAIRbioHeadersTools:::.bh_vendored()
  bad <- prov
  bad$draft_fhgm_vectors$manifest_sha256 <- strrep("0", 64)
  assign("vendored", bad, envir = .bh_state)
  on.exit(rm(vendored, envir = .bh_state), add = TRUE)
  # an abort, not a not-run, not a pass: and no receipt is written by a run that never began
  receipt <- tempfile()
  withr::with_envvar(c(BH_FHGM_RECEIPT = receipt), {
    out <- tryCatch(bh_draft_fhgm_vectors(), condition = function(e) e)
    # `error` first: a *successful* run also returns a bh_conformance object, so the class
    # alone would pass on the very outcome this control is meant to rule out
    expect_true(inherits(out, "error"))
    expect_s3_class(out, "bh_conformance")
    expect_match(conditionMessage(out), "pinned")
    cat(paste0(
      "control 2 (recorded suite digest zeroed): the run refused - ",
      substr(conditionMessage(out), 1L, 90L), "... - and wrote no receipt (",
      file.exists(receipt), ")\n"
    ))
  })
  expect_false(file.exists(receipt))
})

test_that("one byte moved inside checksum coverage turns the labelled draft run red", {
  # The same suite, the same manifest, one fixture changed outside the header block and
  # inside the bytes the file checksum covers. The base layer must still accept (nothing
  # about the header moved), the checksum layer must say stale, and the vector must fail.
  src <- .bh_fhgm_suite_dir()
  root <- tempfile("fhgm-tamper")
  dir.create(root, recursive = TRUE)
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  # the vectors cite ../examples/... relative to the suite, so the sibling tree comes too;
  # a recursive file.copy lands the directory inside an existing target directory
  file.copy(src, root, recursive = TRUE)
  file.copy(file.path(dirname(src), "examples"), root, recursive = TRUE)
  suite <- file.path(root, basename(src))
  target <- file.path(suite, "vectors/valid/supplied-external-model-id.fhgff3.gff3")
  before <- .bh_read_all(target)
  lines <- readLines(target)
  i <- grep("^toy\tpilot\tgene\t10", lines)
  expect_length(i, 1L)
  lines[i] <- sub("ID=toy-a", "ID=toy-A", lines[i])
  writeLines(lines, target)
  after <- .bh_read_all(target)
  # the mutation landed: prove it on bytes, because a control that changed nothing is a
  # pass that means nothing
  expect_false(identical(before, after))
  expect_equal(abs(length(after) - length(before)), 0L)
  expect_equal(sum(as.integer(after) != as.integer(before)), 1L)

  y <- suppressWarnings(bh_draft_fhgm_vectors(suite = suite))
  expect_equal(y$vectors, 92L)
  expect_equal(y$failures, 1L)
  row <- y$results[y$results$status == "fail", ]
  cat(paste0(
    "control 1 (one byte inside checksum coverage): ", y$vectors, " vectors evaluated, ",
    y$failures, " failure (", row$id, ": got_base=", row$got_base,
    " got_checksum=", row$got_checksum, ") - the labelled draft run goes red\n"
  ))
  expect_equal(row$id, "supplied-external-model-id")
  expect_equal(row$got_base, "accept") # base still fine: the header did not move
  expect_equal(row$got_checksum, "stale")
  expect_match(row$reason, "checksum stale vs expected verify")
  # and the untouched vendored suite is untouched: 0 failures there
  expect_equal(suppressWarnings(bh_draft_fhgm_vectors())$failures, 0L)
})

test_that("a model checker that accepts everything is caught, not thanked", {
  # The neutered-loop control, as a standing test. bh_validate_fhgm() is replaced with a
  # version that reports every record valid - the exact failure mode a schema-only port
  # would have - and the run must turn the thirteen comparable expected-rejection vectors
  # into failures instead of passing them.
  y <- .fhgm_run()
  expect_equal(y$failures, 0L)
  cmp_reject <- sum(y$results$status == "pass" & y$results$expected_model == "reject")
  expect_gte(cmp_reject, 1L)

  neutered <- function(path, format = "fhgff3", compressed = NA) {
    list(
      records = data.frame(index = 1L, valid = TRUE, errors = "", modelId = NA_character_,
        stringsAsFactors = FALSE
      ),
      all_valid = TRUE, n_records = 1L, warnings = character(),
      contract = list(commit = NA_character_, sha256 = NA_character_), present = TRUE,
      transport_ok = TRUE
    )
  }
  local_mocked_bindings(bh_validate_fhgm = neutered, .package = "FAIRbioHeadersTools")
  # the mock is live on the path the runner uses - without this line the control below
  # would prove nothing about the runner and everything about a binding nobody called
  expect_true(isTRUE(FAIRbioHeadersTools::bh_validate_fhgm(
    .bh_fhgm_path("vectors/invalid/record-unknown-key.fhgff3.gff3")
  )$all_valid))
  z <- suppressWarnings(bh_draft_fhgm_vectors())
  expect_equal(z$vectors, 92L)
  expect_equal(z$failures, cmp_reject)
  bad <- z$results[z$results$status == "fail", ]
  cat(paste0(
    "control 3 (model checker neutered to accept everything): ", z$failures,
    " of ", cmp_reject, " comparable expected-rejection vectors now disagree - ",
    paste(bad$id, collapse = ", "), " - each reporting 'model pass vs expected reject'\n"
  ))
  expect_setequal(bad$id, y$results$id[y$results$status == "pass" &
    y$results$expected_model == "reject"])
  expect_true(all(grepl("model pass vs expected reject", bad$reason)))
  # base and checksum layers still agree: only the model verdict moved
  expect_equal(sum(bad$got_base == bad$expected_base), nrow(bad))
  expect_equal(sum(bad$got_checksum == bad$expected_checksum), nrow(bad))
})

test_that("a one-item sequence inside a record keeps the shape its bytes gave it", {
  # R's yaml returns an atomic vector for a single-item sequence, which would reach the
  # pinned record contract as a scalar and reject a record whose bytes say array. This is
  # not a hypothetical: the suite's own s6k fixture writes "deposit":["doi:..."] and the
  # record contract declares deposit an array, so an unrepaired read is a false rejection.
  f <- file.path(dirname(.bh_fhgm_suite_dir()), "examples", "s6k",
    "DanaCAF1_S6k.fhgm-models.fhgff3.gff3"
  )
  expect_true(file.exists(f))
  d <- suppressWarnings(bh_fhgm_models(f, draft = "FHGM"))
  expect_equal(d$count, 1L)
  txt <- FAIRbioHeadersTools:::.bh_record_json(d$records[[1]])
  expect_match(txt, '"deposit":\\["doi:10.22002/e86gh-a7p16"\\]', perl = TRUE)
  v <- suppressWarnings(bh_validate_fhgm(f))
  expect_true(v$all_valid)
  expect_equal(v$n_records, 1L)
  # and the flow scanner is what did it, reading the text rather than the contract
  keys <- FAIRbioHeadersTools:::.bh_fhgm_flow_scalar_keys(
    'x-fhgm-models: [{"publication":{"article":"10.1","deposit":["doi:x"]}}]'
  )
  expect_equal(keys, "deposit")
  expect_equal(FAIRbioHeadersTools:::.bh_fhgm_flow_scalar_keys(
    'x-fhgm-models: [{"publication":{"article":"10.1","deposit":["doi:x","doi:y"]}}]'
  ), character())
})

test_that("the repair never invents an array the bytes did not write", {
  # the same fixture with the brackets removed: a genuine scalar must still be rejected by
  # K2, or the shape repair would be contract-driven coercion wearing a different name.
  src <- file.path(dirname(.bh_fhgm_suite_dir()), "examples", "s6k",
    "DanaCAF1_S6k.fhgm-models.fhgff3.gff3"
  )
  tmp <- tempfile(fileext = ".fhgff3.gff3")
  on.exit(unlink(tmp), add = TRUE)
  l <- readLines(src)
  hit <- grep("x-fhgm-models", l, fixed = TRUE)
  expect_length(hit, 1L)
  l[hit] <- sub('"deposit":\\["doi:10.22002/e86gh-a7p16"\\]',
    '"deposit":"doi:10.22002/e86gh-a7p16"', l[hit], perl = TRUE
  )
  writeLines(l, tmp)
  # the mutation, proven on bytes: two characters gone (the bracket pair), the scalar form
  # present, the array form absent
  before <- .bh_read_all(src)
  after <- .bh_read_all(tmp)
  expect_equal(length(after), length(before) - 2L)
  expect_true(grepl('"deposit":"doi:10.22002/e86gh-a7p16"', rawToChar(after), fixed = TRUE))
  expect_false(grepl('"deposit":[', rawToChar(after), fixed = TRUE))
  v <- suppressWarnings(bh_validate_fhgm(tmp))
  expect_false(v$all_valid)
  expect_match(v$records$errors[[1]], "rejected|additionalProperties|type")
})

test_that("a rule label this build has no note for is still reported as a gap", {
  # upstream may add a rule to its vocabulary; the runner must not crash and must not
  # read an unmapped label as covered
  note <- FAIRbioHeadersTools:::.bh_fhgm_rule_note
  expect_match(note("K9"), "K9")
  expect_match(note("K9"), "no note recorded")
  expect_match(note("K3"), "modelId uniqueness")
})
