# Generated manually for r28extendrprobe (disposable qualification probe).
# Not a production wrapper.

#' @useDynLib r28extendrprobe, .registration = TRUE
NULL

echo_raw <- function(x) .Call(wrap__echo_raw, x)
raw_with_nul <- function() .Call(wrap__raw_with_nul)
count_raw_bytes <- function(x) .Call(wrap__count_raw_bytes, x)
non_utf8_raw <- function() .Call(wrap__non_utf8_raw)
roundtrip_raw <- function(x) .Call(wrap__roundtrip_raw, x)
structured_ok <- function() .Call(wrap__structured_ok)
structured_err_result <- function() .Call(wrap__structured_err_result)
fail_with_message <- function(msg) .Call(wrap__fail_with_message, msg)
cleanup_probe <- function(path, should_fail) .Call(wrap__cleanup_probe, path, should_fail)
panic_probe <- function() .Call(wrap__panic_probe)
boundary_check_f64 <- function(x) .Call(wrap__boundary_check_f64, x)
boundary_roundtrip_i64_string <- function(x) .Call(wrap__boundary_roundtrip_i64_string, x)
rust_version_info <- function() .Call(wrap__rust_version_info)
