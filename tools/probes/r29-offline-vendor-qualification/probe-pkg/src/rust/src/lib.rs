use extendr_api::prelude::*;
use std::fs;

/// Echo raw bytes unchanged.
#[extendr]
fn echo_raw(x: Raw) -> Raw {
    x
}

/// Return raw bytes containing embedded NULs.
#[extendr]
fn raw_with_nul() -> Raw {
    Raw::from_bytes(&[0x41, 0x00, 0x42, 0x00, 0x43])
}

/// Count raw bytes (proves NUL bytes are preserved in transit).
#[extendr]
fn count_raw_bytes(x: Raw) -> Rint {
    Rint::from(x.len() as i32)
}

/// Return raw bytes that are not valid UTF-8.
#[extendr]
fn non_utf8_raw() -> Raw {
    Raw::from_bytes(&[0x80, 0x81, 0xff, 0x41, 0x00])
}

/// Roundtrip raw bytes through a Vec<u8> copy (exercises conversion path).
#[extendr]
fn roundtrip_raw(x: Raw) -> Robj {
    let bytes: Vec<u8> = x.as_slice().to_vec();
    let nul_count = bytes.iter().filter(|b| **b == 0).count() as i32;
    let utf8_ok = std::str::from_utf8(&bytes).is_ok();
    list!(
        len = bytes.len() as i32,
        nul_count = nul_count,
        utf8_ok = utf8_ok,
        bytes = Raw::from_bytes(&bytes)
    )
    .into()
}

/// Structured result: success case.
#[extendr]
fn structured_ok() -> Robj {
    list!(
        status = "ok",
        code = "PROBE.OK",
        value = 42_i32,
        warnings = Strings::new(0),
        details = list!(layer = "probe", exact = true)
    )
    .into()
}

/// Structured result: error represented as data (not R condition).
#[extendr]
fn structured_err_result() -> Robj {
    list!(
        status = "error",
        code = "PROBE.EXAMPLE_ERROR",
        message = "example structured error",
        class = "r28_probe_error"
    )
    .into()
}

/// Fail with an R error condition via extendr error conversion.
#[extendr]
fn fail_with_message(msg: String) -> Result<i32, Error> {
    Err(Error::Other(msg))
}

struct DropMarker {
    path: String,
    label: String,
}

impl Drop for DropMarker {
    fn drop(&mut self) {
        // Record cleanup. Best-effort; probe evidence is checked from R side.
        let _ = fs::write(&self.path, format!("dropped:{}", self.label));
    }
}

/// Exercise cleanup across success/error paths.
/// Writes a drop marker file when the Rust value is dropped.
#[extendr]
fn cleanup_probe(path: String, should_fail: bool) -> Result<String, Error> {
    let marker_path = format!("{}.drop", path);
    let _ = fs::remove_file(&marker_path);
    let _ = fs::write(&path, "alive");
    let guard = DropMarker {
        path: marker_path.clone(),
        label: if should_fail { "error".into() } else { "ok".into() },
    };
    if should_fail {
        // guard is dropped during return/propagation through extendr wrapper.
        return Err(Error::Other(format!("intentional failure; drop={}", guard.path)));
    }
    let out = format!("ok; drop={}", guard.path);
    drop(guard);
    Ok(out)
}

/// Intentional panic to observe extendr panic-to-R-error boundary.
#[extendr]
fn panic_probe() -> i32 {
    panic!("r28 probe intentional panic");
}

/// Check f64 value against the 2^53-1 consumer integer boundary.
/// Does NOT silently round; reports boundary classification and exactness.
#[extendr]
fn boundary_check_f64(x: f64) -> Robj {
    const MAX_SAFE: f64 = 9_007_199_254_740_991.0; // 2^53 - 1
    let finite = x.is_finite();
    let is_integer_valued = finite && x.fract() == 0.0;
    let abs = x.abs();
    let exceeds = is_integer_valued && abs > MAX_SAFE;
    let within = is_integer_valued && abs <= MAX_SAFE;
    let classification = if !finite {
        "non-finite"
    } else if !is_integer_valued {
        "non-integer"
    } else if exceeds {
        "exceeds-2^53-1"
    } else {
        "within-2^53-1"
    };
    // For integer-valued doubles within i64 range, represent exact as string via i64.
    // For values beyond 2^53-1, do not claim exact integer from f64; report refusal/warning.
    let exact_available = within;
    let exact_string: Robj = if within {
        Robj::from(format!("{}", x as i64))
    } else {
        r!(NA_STRING)
    };
    list!(
        input = x,
        finite = finite,
        integer_valued = is_integer_valued,
        exceeds_2pow53_minus_1 = exceeds,
        within_2pow53_minus_1 = within,
        classification = classification,
        exact_string = exact_string,
        exact_available = exact_available,
        policy = "refuse-or-lossless-required-above-2^53-1"
    )
    .into()
}

/// Parse an integer string losslessly and check against 2^53-1 boundary.
/// Returns structured result; never converts large integers to f64.
#[extendr]
fn boundary_roundtrip_i64_string(x: String) -> Robj {
    const MAX_SAFE_I64: i64 = 9_007_199_254_740_991; // 2^53 - 1
    match x.trim().parse::<i64>() {
        Ok(v) => {
            // Avoid i64::MIN.abs() overflow; compare against signed bounds directly.
            let exceeds = v < -MAX_SAFE_I64 || v > MAX_SAFE_I64;
            list!(
                status = "ok",
                input = x,
                parsed_i64 = v,
                exact_string = format!("{}", v),
                exceeds_2pow53_minus_1 = exceeds,
                within_2pow53_minus_1 = !exceeds,
                classification = if exceeds { "exceeds-2^53-1" } else { "within-2^53-1" },
                policy = "lossless-string-or-i64; no silent f64 rounding"
            )
            .into()
        }
        Err(e) => list!(
            status = "parse_error",
            input = x,
            message = format!("{}", e),
            classification = "unparsed"
        )
        .into(),
    }
}

/// Report compile-time rust/extendr info for receipt.
#[extendr]
fn rust_version_info() -> Robj {
    list!(
        rustc_version = option_env!("PROBE_RUSTC_VERSION").unwrap_or("unknown"),
        rustc_host = option_env!("PROBE_RUSTC_HOST").unwrap_or("unknown"),
        cargo_pkg_rust_version = env!("CARGO_PKG_RUST_VERSION"),
        extendr_api_version = "0.9.0",
        probe = "r28extendrprobe"
    )
    .into()
}

extendr_module! {
    mod r28extendrprobe;
    fn echo_raw;
    fn raw_with_nul;
    fn count_raw_bytes;
    fn non_utf8_raw;
    fn roundtrip_raw;
    fn structured_ok;
    fn structured_err_result;
    fn fail_with_message;
    fn cleanup_probe;
    fn panic_probe;
    fn boundary_check_f64;
    fn boundary_roundtrip_i64_string;
    fn rust_version_info;
}
