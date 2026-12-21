//! Thin extendr adapter over the shared FAIR-bioHeaders Rust core (Tools-R #28).
//!
//! ALL FH* semantics live in `fair-bioheaders-tools`; this crate only converts
//! native R values and structured results — no parsing, no second
//! implementation, no fallbacks. Every function here exists only in this
//! compiled Rust library: if the library is missing or mislinked, `.Call`
//! fails at package load; nothing here can silently reach a legacy path.
//!
//! SPDX-License-Identifier: MPL-2.0

use extendr_api::prelude::*;

/// SHA-512/256 of `bytes` (FIPS 180-4 section 5.3.8; docs/FORMAT.md rule R4),
/// computed by the shared engine, returned as canonical padded base64
/// (44 characters). Input is raw bytes exactly as R holds them (NUL included).
#[extendr]
fn digest_sha512_256_b64(bytes: Vec<u8>) -> String {
    fair_bioheaders_tools::checksum::sha512_256_base64(&bytes)
}

/// Raw 32-byte digest as an R raw vector: the engine's canonical base64
/// decoded with the same `data-encoding` alphabet the engine encoded with
/// (a lossless, injective re-rendering of the identical engine output).
#[extendr]
fn digest_sha512_256_raw(bytes: Vec<u8>) -> Robj {
    let b64 = fair_bioheaders_tools::checksum::sha512_256_base64(&bytes);
    Robj::from(data_encoding::BASE64.decode(b64.as_bytes()).unwrap_or_default())
}

/// Lowercase hex of the same engine digest.
#[extendr]
fn digest_sha512_256_hex(bytes: Vec<u8>) -> String {
    let raw = data_encoding::BASE64
        .decode(
            fair_bioheaders_tools::checksum::sha512_256_base64(&bytes).as_bytes(),
        )
        .unwrap_or_default();
    data_encoding::HEXLOWER.encode(&raw)
}

/// Reachability/identity probe for the installed-package check: the probe
/// digest below can only be produced by the engine linked into THIS library.
#[extendr]
fn backend_probe() -> List {
    let probe = b"FAIR-bioHeaders R extendr lane probe \0 (Tools-R #28)";
    list!(
        backend = "rust/extendr/fair-bioheaders-tools",
        probe_b64 = fair_bioheaders_tools::checksum::sha512_256_base64(probe),
        digest_len = 32i64
    )
}

/// Docs/FORMAT.md rule R4: canonical padded base64 of a 32-byte SHA-512/256
/// digest, decided by the engine's own `checksum::is_canonical_base64_digest`
/// over exact UTF-8 bytes (Tools-R #28 slice 2). No R-side alphabet copy.
#[extendr]
fn is_canonical_base64_digest(value: Vec<u8>) -> bool {
    fair_bioheaders_tools::checksum::is_canonical_base64_digest(&value)
}

/// Docs/FORMAT.md rule R5: the checksum line (root indentation, unquoted key,
/// spacing and value shape) decided by the engine's
/// `checksum::checksum_line_is_strict`. Input is the line WITHOUT the `;~` /
/// `#~` prefix; the terminator may be absent (R strips it before calling).
#[extendr]
fn checksum_line_is_strict(line_without_prefix: Vec<u8>) -> bool {
    fair_bioheaders_tools::checksum::checksum_line_is_strict(&line_without_prefix)
}

/// Docs/FORMAT.md rule G1 (FHGFF3 line 1): `##gff-version 3`, optionally with
/// a `.x.y` numeric suffix, then spaces/tabs only — decided by the engine's
/// framing::is_gff3_version_line over exact UTF-8 bytes (Tools-R #28 slice 3).
#[extendr]
fn is_gff3_version_line(line: Vec<u8>) -> bool {
    fair_bioheaders_tools::framing::is_gff3_version_line(&line)
}

/// Release-tag FORM (`vN.N.N`, ASCII digits): decided by the engine's
/// selection::is_release over exact bytes (Tools-R #28 slice 4). Bytes that
/// are not valid UTF-8 are not a release, which matches the previous R
/// regex's verdict for every input the reader can produce.
#[extendr]
fn selection_is_release(text: Vec<u8>) -> bool {
    std::str::from_utf8(&text)
        .map(fair_bioheaders_tools::selection::is_release)
        .unwrap_or(false)
}

// Input-conversion failures inside extendr (e.g. a non-raw passed directly to
// a wrap__ entry point) become native R error conditions, never values —
// exercised in tests/testthat/test-rust-digest.R.

extendr_module! {
    mod fhrdigest;
    fn digest_sha512_256_b64;
    fn digest_sha512_256_raw;
    fn digest_sha512_256_hex;
    fn backend_probe;
    fn is_canonical_base64_digest;
    fn checksum_line_is_strict;
    fn is_gff3_version_line;
    fn selection_is_release;
}
