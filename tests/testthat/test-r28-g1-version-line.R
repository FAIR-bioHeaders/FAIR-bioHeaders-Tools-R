# Tools-R #28 slice 3: the G1 FHGFF3 line-1 grammar is decided by the
# vendored engine's framing::is_gff3_version_line (extendr op 6). The
# expectations below are the pre-migration baseline characterization
# (18 variants, unit + bh_read end-to-end): accept 6, reject 12.

G1_OK <- c("##gff-version 3", "##gff-version 3.2.6", "##gff-version 3.10.110",
           "##gff-version 3   ", "##gff-version 3\t", "##gff-version 3.2.6 ")
G1_BAD <- c("##gff-version3", "##gff-version 4", "##gff-version 30",
            "##gff-version 3.2", "##gff-version 3..", "##gff-version 3.2.6.7",
            "##gff-version 3x", "##gff-version 3\x0b", "##GFF-VERSION 3",
            "#gff-version 3", "##gff-version 3.\u0665.\u0665")

b0 <- paste0(strrep("A", 43), "=")

frame_g1 <- function(line1) {
  b <- charToRaw(paste0(line1, "\n#~genome: g\n#~checksum: ", b0,
                        "\nseq1\t.\tgene\t1\t2\t.\t.\t.\ts\n"))
  .bh_frame(b, "fhgff3", complete = TRUE)
}

test_that("G1 acceptance matches the pre-migration baseline", {
  for (l in G1_OK) {
    fr <- frame_g1(l)
    expect_false(any(grepl("^G1:", fr$why, perl = TRUE)), info = l)
  }
  for (l in G1_BAD) {
    fr <- frame_g1(l)
    expect_true(any(grepl("^G1: line 1 is not", fr$why, perl = TRUE)), info = l)
  }
  # CR-terminated line 1: stripped as terminator before the check; still valid.
  expect_false(any(grepl("^G1:", frame_g1("##gff-version 3\r")$why, perl = TRUE)))
})

test_that("the engine predicate answers op 6 directly, with no R grammar left", {
  gb <- function(l) .bh_rust$gff_version_line(charToRaw(enc2utf8(l)))
  expect_true(gb("##gff-version 3"))
  expect_true(gb("##gff-version 3.2.6\t"))
  expect_false(gb("##gff-version 3."))
  expect_false(gb("##gff-version 3.2."))
  expect_false(gb("##gff-version 3.2.6x"))
  expect_false(gb(""))
  # No R-side grammar remains: the framing function's own code must not
  # contain any regex character-class for the version digits.
  frame_src <- paste(deparse(body(.bh_frame)), collapse = "\n")
  expect_false(grepl("[0-9]", frame_src, fixed = TRUE))
})

test_that("bh_read keeps the exact baseline G1 reporting end-to-end", {
  one <- function(line1) {
    p <- tempfile(fileext = ".fhgff3.gff3")
    b <- charToRaw(paste0(line1, "\n#~genome: g\n#~checksum: ", b0,
                          "\nseq1\t.\tgene\t1\t2\t.\t.\t.\ts\n"))
    con <- file(p, "wb"); writeBin(b, con); close(con)
    on.exit(unlink(p))
    grep("^G1:", bh_read(p)$issues, value = TRUE, perl = TRUE)
  }
  expect_length(one("##gff-version 3"), 0)
  expect_equal(one("##gff-version 4"),
               "G1: line 1 is not '##gff-version 3' or '##gff-version 3.x.y'")
})
