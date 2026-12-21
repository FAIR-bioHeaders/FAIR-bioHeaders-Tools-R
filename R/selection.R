#' Schema selection: rules V1 to V7 of docs/SCHEMA-VERSIONS.md
#'
#' A record names the schema it follows in its `schema` value and the version of that
#' contract in `schemaVersion`; a reader looks only at `schema` to decide which contract
#' to apply. The rules are exact-match URL patterns, and the outcomes differ in kind:
#'
#' * V1 raw-main selects this package's current copy of that type.
#' * V2/V3 a release tag or its w3id alias selects that release's copy, if held.
#' * V4 a ref that is neither `main` nor a held release, or a release with no contract of
#'   that type, is `unsupported-version`: the file is not checked against another schema,
#'   and the message names the value and the releases this tool has.
#' * V5 any other value is FHR against the current FHR schema - the behaviour FHR's
#'   unconstrained `schema` field has always had. This is where a made-up
#'   `…/fht/v0.7.0` URL lands: an unpublished type has no registry row, so no release
#'   number is invented for it and the lane never reads it as a draft.
#' * V6 raw-main plus the *number* 1 is an FHR 1 record, checked against v0.3.1's schema
#'   and warned about as deprecated, not invalid.
#' * V7 an unreleased draft, recognised only when the caller asked for the lane, read
#'   against the bytes this package was built with and warned about on every record.
#'
#' @name selection
NULL

# One shared definition of what a REGISTERED release citation looks like, so the
# released selection below and the FHGM K1 carrier test (R/fhgm.R) cannot drift:
# they diverged at 2a6343f, where K1 refused `.../fhgff3/v0.6.0/` - a spelling the
# selection layer has always accepted here (one optional trailing slash) and that
# the checker's own base registry explicitly registers (FHGM-Specification
# development/model/base-schemas.json lists each release's w3id URL "with and
# without the trailing slash", plus the raw tag URL under both repository names).
# The release-tag FORM itself is decided by the engine (selection::is_release,
# op 7, Tools-R #28 slice 4); the trailing-slash POLICY (w3id accepts one, the
# raw tag URL accepts none) is citation plumbing and lives exactly once here.
.bh_spec_repo_re <- "(?:FHR|FAIR-bioHeaders)-Specification"

#' Release-tag FORM decided by the engine, byte-exact (op 7). NA/non-character
#' inputs are never a release form, matching the previous regex verdicts.
#' @noRd
.bh_release_form <- function(text) {
  is.character(text) && length(text) == 1L && !is.na(text) &&
    .bh_rust$is_release(charToRaw(enc2utf8(text)))
}

#' The release a registered citation names, or NA when the URL answers to no
#' registered shape: w3id release URL (its remainder, one optional trailing
#' slash stripped, must have engine release form) or the raw tag URL for
#' `<type>.json` at a release tag under either specification repository name
#' (no trailing slash anywhere - neither this selection nor the upstream
#' registry admits one, and the pair of verdicts must agree, which
#' test-fhgm-lane.R pins for exactly these shapes).
#' @noRd
.bh_citation_release <- function(w3id_re, raw_re, url) {
  m <- regmatches(url, regexec(w3id_re, url))[[1L]]
  if (length(m)) {
    cand <- sub("/$", "", m[[2L]])
    if (.bh_release_form(cand)) return(cand)
  }
  m <- regmatches(url, regexec(raw_re, url))[[1L]]
  if (length(m) && .bh_release_form(m[[2L]])) return(m[[2L]])
  NA_character_
}

.bh_raw_re <- paste0(
  "^https://raw\\.githubusercontent\\.com/FAIR-bioHeaders/",
  .bh_spec_repo_re, "/(.+?)/(fhr|fhp|fhgff3)\\.json$"
)
# V3 w3id capture: type plus the whole remainder; RELEASE FORM (after at most
# one trailing slash) is engine-decided. A remainder that is not release-shaped
# leaves the whole pattern unmatched for selection purposes, exactly as before.
.bh_w3id_re <- "^https://w3id\\.org/fair-bioheaders/(fhr|fhp|fhgff3)/(.*)$"
# Raw citation of one type under either repository name (K1 and friends): the
# greedy middle segment must itself be an engine-validated release form.
.bh_tagged_raw_re <- function(type) {
  paste0("^https://raw\\.githubusercontent\\.com/FAIR-bioHeaders/",
    .bh_spec_repo_re, "/(.+)/", type, "\\.json$")
}
.bh_release_w3id_re <- function(type) {
  paste0("^https://w3id\\.org/fair-bioheaders/", type, "/(.*)$")
}
.bh_types_by_file <- c(fhr = "FHR", fhp = "FHP", fhgff3 = "FHGFF3")

#' Chooses the contract for a `schema` value.
#'
#' @param value The record's `schema` value.
#' @param schema_version The record's `schemaVersion`, when known (rule V6 needs it).
#' @param draft Draft-lane request: `FALSE` (default) or a character vector of draft
#'   types to recognise, for example `"FHT"`. Only the raw-main URL of the development
#'   repository that owns the type is in the lane.
#' @return A list with `rule`, `header_type`, `release`, `file`, `schema_version`,
#'   `status` (`released`, `fhr1`, `draft` or `unsupported`), `message` and `warnings`.
#' @examples
#' bh_select("https://w3id.org/fair-bioheaders/fhr/v0.6.0", "2.1")  # V3, released FHR
#' bh_select("https://example.org/unknown/1", NULL)                 # refused, not guessed
#' @export
bh_select <- function(value, schema_version = NULL, draft = FALSE) {
  reg <- .bh_registry()
  lane <- .bh_lane_types(draft)

  pick <- function(type, release, rule) {
    v <- reg$releases[[release]][[.bh_type_name(type)]]
    if (is.null(v)) {
      return(.bh_unsupported(value, .bh_type_name(type), rule,
        paste0(.bh_type_name(type), ": unsupported schema version: ", value,
               " (release ", release, " registers no contract of this type; this tool has ",
               .bh_type_name(type), " schemas for ",
               paste(bh_releases(.bh_type_name(type)), collapse = ", "), ")")))
    }
    row <- .bh_contract_row(.bh_type_name(type), v)
    if (is.null(row)) {
      return(.bh_unsupported(value, .bh_type_name(type), rule,
        paste0(.bh_type_name(type), ": unsupported schema version: ", value,
               " (this tool has ", .bh_type_name(type), " schemas for ",
               paste(bh_releases(.bh_type_name(type)), collapse = ", "), ")")))
    }
    list(
      rule = rule, header_type = .bh_type_name(type), release = release,
      file = .bh_inst("schemas", row$file), schema_version = as.character(v),
      status = "released", message = NA_character_, warnings = character()
    )
  }

  if (!is.character(value) || length(value) != 1L || is.na(value)) {
    return(pick("fhr", reg$current, "V5"))
  }

  # the ref is kept whole, slashes included: `refs/heads/main` is a raw GitHub ref, but it
  # is neither `main` nor a release tag, so rule V4 rejects it rather than V5 reading it as
  # some other file
  m <- regmatches(value, regexec(.bh_raw_re, value, perl = TRUE))[[1L]]
  if (length(m)) {
    ref <- m[[2L]]
    file <- m[[3L]]
    if (ref == "main") {
      # V6 before V1: raw-main plus the number 1 is an FHR 1 record, not a current one
      if (file == "fhr" && .bh_is_number_one(schema_version)) {
        row <- .bh_contract_row("FHR", "1")
        if (is.null(row)) {
          return(.bh_unsupported(value, "FHR", "V6",
            "FHR: the v0.3.1 contract this FHR 1 record needs is not bundled"))
        }
        return(structure(list(
          rule = "V6", header_type = "FHR", release = "v0.3.1",
          file = .bh_inst("schemas", row$file), schema_version = "1",
          status = "fhr1", message = NA_character_,
          warnings = paste0(
            "FHR: warning: schemaVersion 1 via the raw-main schema URL is read as ",
            "FHR 1 (v0.3.1); cite https://w3id.org/fair-bioheaders/fhr/v0.3.1 or move ",
            "to schemaVersion \"2.0\""
          )
        ), class = "bh_selection"))
      }
      return(pick(file, reg$current, "V1"))
    }
    if (.bh_release_form(ref)) {
      if (!ref %in% names(reg$releases)) {
        return(.bh_unsupported(value, .bh_type_name(file), "V4",
          paste0(.bh_type_name(file),
                 ": unsupported schema version: ", value, " (this tool has ",
                 .bh_type_name(file), " schemas for ",
                 paste(bh_releases(.bh_type_name(file)), collapse = ", "), ")")))
      }
      return(pick(file, ref, "V2"))
    }
    return(.bh_unsupported(value, .bh_type_name(file), "V4",
      paste0(.bh_type_name(file),
             ": unsupported schema version: ", value, " (this tool has ",
             .bh_type_name(file), " schemas for ",
             paste(bh_releases(.bh_type_name(file)), collapse = ", "), ")")))
  }

  m <- regmatches(value, regexec(.bh_w3id_re, value))[[1L]]
  if (length(m)) {
    release <- sub("/$", "", m[[3L]])
    if (.bh_release_form(release)) {
    type <- m[[2L]]
    if (!release %in% names(reg$releases)) {
      return(.bh_unsupported(value, .bh_type_name(type), "V4",
        paste0(.bh_type_name(type),
               ": unsupported schema version: ", value, " (this tool has ",
               .bh_type_name(type), " schemas for ",
               paste(bh_releases(.bh_type_name(type)), collapse = ", "), ")")))
    }
    return(pick(type, release, "V3"))
    }
  }

  # V7: only a raw-main URL of the development repository that owns a draft type, and
  # only when the caller asked for the lane.
  for (t in names(lane)) {
    if (isTRUE(lane[[t]]) && identical(value, .bh_draft_citation(t))) {
      return(.bh_draft_selection(t, value))
    }
  }

  # V5
  pick("fhr", reg$current, "V5")
}

.bh_type_name <- function(x) {
  if (is.na(x)) return(NA_character_)
  .bh_types_by_file[[as.character(x)]]
}

.bh_is_number_one <- function(v) {
  is.numeric(v) && length(v) == 1L && !is.na(v) && v == 1
}

.bh_unsupported <- function(value, type, rule, message) {
  structure(list(
    rule = rule, header_type = type,
    release = NA_character_, file = NA_character_, schema_version = NA_character_,
    status = "unsupported", message = message, warnings = character()
  ), class = "bh_selection")
}

#' @export
print.bh_selection <- function(x, ...) {
  cat("<bh_selection ", if (is.na(x$header_type)) "?" else x$header_type,
      " ", x$release %||% NA_character_, " rule ", x$rule, " ", x$status, ">\n", sep = "")
  if (!is.null(x$message) && !is.na(x$message)) cat("  ", x$message, "\n", sep = "")
  invisible(x)
}
