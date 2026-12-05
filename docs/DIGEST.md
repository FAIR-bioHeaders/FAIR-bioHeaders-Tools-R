# Digest decision: how this package obtains SHA-512/256

Date: **2026-11-14**. Host of measurement: macOS 14 arm64, R 4.6.1. This record
implements the instruction that the R real SHA-512/256 route be resolved
**explicitly** under the native-first direction, with no silent Python delegation,
no truncated SHA-512, and no quietly wrong schema engine.

## The constraint

The FAIR-bioHeaders file checksum is **SHA-512/256** - the 32-byte member of the
SHA-512 family defined in FIPS 180-4 section 5.3.8, written as canonical padded
base64 (docs/FORMAT.md rule R4). It is not SHA-512 truncated to 32 bytes. Truncating
a SHA-512 digest is a *different algorithm* with a different initial hash value, and
it produces a plausible 44-character base64 string for every file:

    SHA-512("abc")   = ddaf35a193617aba...   (64 bytes, FIPS 180-4 example)
    SHA-512/256("abc") = 53048e2681941ef9...  (32 bytes, NIST CVL 512/256 example)

A wrong route therefore fails *closed-looking*: every checksum silently mismatches
live files, and every fixture built the same wrong way still passes. This is the
failure mode the design below exists to make impossible.

## What the R ecosystem provides (measured, docs/CAPABILITY.md, re-verified 2026-11-14)

| candidate | SHA-512/256? | finding |
| --- | --- | --- |
| `digest` 0.6.39 (current CRAN) | **no** | not even `sha384`; `sha512` only. Truncation is not this algorithm |
| R `openssl` 2.4.2 / 2.5.0 | **no** | `digest_create()` exposes md5/sha1/sha256/sha512-family names without SHA-512/256 |
| system `openssl dgst -sha512-256` | yes | proven byte-exact three ways over all 87 valid sequence vectors in the capability study, but: a PATH dependency on a specific CLI and its flag spelling, behaviour verified on one macOS host, and a package that shells out for its central guarantee |
| Python delegation (subprocess to the reference toolkit) | yes | rejected outright by the native-first direction of issues #3/#4 and by the primary acceptance job installing no Python at all |
| `jsonvalidate`'s V8 engine (hash inside V8) | possible | rejected: couples the file checksum to the lifetime and internals of a transitive hard dependency, untestable apart from the schema layer, and V8's `crypto.subtle` support is async - it does not fit `.Call`-style sync use or streaming |
| **vendored FIPS 180-4 core in `src/`** | yes | **chosen** |

## The Rust lane (Tools-R #28, 2026-12-04): the shared engine now computes the checksum

The SHA-512/256 **one-shot digest** (`bh_sha512_256()` in all three encodings, and
therefore `bh_sha512_256_b64()`) is now computed by the shared FAIR-bioHeaders Rust
core — `fair-bioheaders-tools::checksum::sha512_256_base64`, the same engine the
Python/Rust federation ships — reached through a thin **extendr** adapter under
`src/rust/` (maintainer decision 7 on R #28: extendr, not the C ABI; the adapter
converts values only and contains no FH* logic). The engine crate is vendored
verbatim from the immutable tag `core-v0.4.0` and the whole Rust dependency set
builds **offline** from `src/rust/vendor.tar.xz`; exact digests and the generation
commands are in `src/rust/PROVENANCE-RUST.json`, and the acceptance test suite
re-checks them (`test-rust-digest.R`).

The load-time discipline is unchanged in kind and stronger in reach: `.onLoad`
still runs the vendored C self-test for the code that remains C, and now also
resolves every extendr entry point and runs a **linked-engine probe digest of a
fixed message containing an embedded NUL** through Rust, compared against the
value independently produced by `openssl dgst -sha512-256` and Python `hashlib`
(`Nb20OjIsPjYdc/VybIo3Uv6BQ0KZsg23Q75LkRPoVaQ=`, computed 2026-12-04). A missing,
stripped or mislinked Rust library means the package refuses to load; the
sha512-256 algorithm number is no longer passed to `C_digest` anywhere, so no
silent legacy fallback is reachable for this operation (asserted structurally in
the tests, and the differential against the retained C implementation is
supplemental, not the acceptance).

**Still on the vendored C core (remaining #28 cutover, deliberately unchanged
here):** plain SHA-512 (`bh_sha512`), the incremental stream API
(`bh_digest_stream*`) and its rule-R10 line scan, the strict gzip reader
(`src/gz.c`), and the framing/YAML paths in `R/read.R` that feed the streams —
each will move to the engine on its own reviewed slice while the `bh_*` API and
byte semantics stay. Supporting-precision policy is untouched (Decision 9/12:
the 2^53−1 C1 limit remains R-side structured behaviour).

## The original route (2026-11-14): vendored C core (`src/sha512.c`, `src/entry.c`, `src/scan.c`)

Reasons, against the alternatives in the same table:

1. **No new external package dependency, plus `zlib` for strict gzip framing.** `Imports:`
   stays `digest, jsonlite, jsonvalidate, yaml` (`digest` for SHA-256 provenance pins only,
   never for the file checksum). A C compiler and `zlib` (`PKG_LIBS = -lz` in `src/Makevars`
   and `src/Makevars.win`) are declared in `DESCRIPTION` `SystemRequirements` and are present
   on standard R toolchains and CRAN/Bioconductor CI images. Alongside the vendored SHA-512/256
   core (`src/sha512.c`), `src/gz.c` uses `zlib` directly for the compressed transport because
   R's base `gzfile()` connection is too lenient for rule-R1 checksum verification: `gzfile()`
   silently drops trailing bytes after the last gzip member (so a file with trailing garbage
   would verify as valid) and surfaces a CRC-32 mismatch or truncated member only as a
   connection warning or unclassed read error. `src/gz.c` parses each RFC 1952 member header,
   inflates raw deflate blocks across single- or multi-member streams (including BGZF and
   permitted zero-byte padding between or after members), verifies every member's CRC-32 and
   ISIZE length trailer, and raises a classed `bh_input` error on truncation, corruption or
   non-zero trailing bytes. No PATH assumptions, no libcrypto symbol-name roulette.
2. **It is self-testing at load time.** `.onLoad` runs `bh_selftest()`
   (`src/entry.c`), which recomputes the published sample digests through the
   *compiled* code: SHA-512/256 of `"abc"` = `53048e2681941ef99b2e29b76b4c7dabe4c2d0c634fc6d46e0e2f13107e7af23`
   and of the FIPS 180-4 112-character two-block message =
   `3928e184fb8690f840da3988121d31be65cb9d3ef83ee6146feac861e19b563a`
   (NIST CVL worked example "Secure Hash Algorithm, Message Digest Length = 512/256",
   retrieved 2026-11-14), plus SHA-512("abc") = `ddaf35a193617aba...` through the
   same core with the 5.3.1 IV, and the 112-char message fed **one byte at a time**
   to prove the streaming path equals the one-shot path exactly at the length where
   padding needs a second block. A build that hashes differently **refuses to load**.
3. **The initial values are the published constants** (FIPS 180-4 5.3.8), carried in
   the source with their section numbers, and the SHA-512 IV is also present so the
   shared compression function can be proven correct independently of the 512/256
   truncation-by-design - the thing that distinguishes "right algorithm" from
   "reproduced one value by luck".

### Evidence the route rests on

- **Published constants:** the two NIST CVL 512/256 digests and the IV above, pinned
  in `tests/testthat/test-digest-vectors.R` and re-checked at every load.
- **Independent implementations, same bytes:** all **87** valid sequence-format
  vectors of the shared v0.6.0 suite - whose `checksum:` lines were produced by the
  reference Python toolkit and reviewed upstream - are reproduced exactly by the
  vendored core through the full R3 rule path (decompress, exclude the checksum line
  and its terminator, hash the rest) in `test-digest-fixtures.R`; and whole decompressed
  files (without the R3 exclusion) match CPython `hashlib.new("sha512_256")` **87/87**
  plus the three FIPS sample messages, measured on this host 2026-11-14 and reproducible
  with `tools/differential_hashlib.py` plus `tools/differential_hashlib.R` (a labelled,
  non-gating supplemental CI job; acceptance itself is native and the primary job
  installs no Python).
- **The trap is pinned, not just described:** `test-digest-vectors.R` records what
  truncated SHA-512 *would have written* for several fixture inputs and asserts the
  package writes the SHA-512/256 value instead.

### Accepted cost

Compiled code in a scientific R package (a C compiler at install; platform CI coverage
becomes meaningful). Mitigations: the load-time self-test, the pinned vectors, and
`R CMD check` "checking compiled code" in CI on two OSes.

## The schema-engine decision (companion constraint)

The released contracts declare JSON Schema **draft/2020-12**. `jsonvalidate` 1.5.0
validates that dialect correctly only with `engine = "ajv"`; its *default* engine
`"imjv"` was measured wrong on 8/32 dialect probes (docs/CAPABILITY.md), mis-verifying
in **both** directions. This package therefore:

- names the engine once (`.bh_engine <- "ajv"`, `R/validate.R`) and exposes no argument to change it;
- runs `bh_dialect_probe()` (version-gated `if`/`then`, `contains`+`minContains`,
  `prefixItems`, asserted `format`) before every validation and refuses to report a
  verdict if any probe stops firing;
- pins the contrast in `test-engine-pin.R` against **released vector records** whose
  expected verdicts are the shared manifest's, with the live measurement
  `ajv 17/17; imjv mis-verifies 5/17 (2 silent accepts, 3 false rejects)` printed on
  every run, so the regression test fails if the engines ever converge or drift.

`format` is asserted, as `docs/SCHEMA-VERSIONS.md` requires of a conforming validator.


### Review-fix verification boundaries

The complete engine manifest is checked by the packaged test helper, not a
`tools/` file absent from source tarballs. It enforces exact sorted file sets,
counts, per-file size/digest, the aggregate manifest digest and the sole named
workspace-narrowing exception. The recorder verifies every snapshot file against
the immutable engine commit before it can update this manifest.

The mutation control first verifies a complete copy, then changes `value.rs`
and requires its digest-specific error with no missing-file errors. Extra files
and fractional/mismatched manifest counts are rejected separately. Historical
packaging receipts remain unchanged.

Windows configuration is target-checked (GNU host or an installed GNU target),
and links the selected archive before its native import libraries. Configuration
controls are not a native Windows/Rtools installation test: that platform still
requires its own qualification under #29. The detected Cargo executable is the
one recorded in the generated Makevars file.
