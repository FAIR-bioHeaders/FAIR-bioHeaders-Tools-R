# r29 native Windows qualification probe (Tools-R #29)

**Purpose.** Produce REAL Windows/Rtools receipts for the packaged
Rust lane introduced by R #44 (merged at `2f29d94`). Executed only by
`.github/workflows/r29-windows-qualification.yml` on a GitHub-hosted
`windows-latest` runner; `receipt-windows.json` here is the committed output
for historical commit `39b4b9bfeef3f94aa965660a3a9e4813fc0bb1ea`.
For a PR decision, use the Windows workflow artifact for the current PR head.
Require a passing run and a receipt whose `commit.head` equals the reviewed SHA.
The committed snapshot alone cannot establish #29 acceptance.

**What it proves (closed required-case set, #43 accounting discipline):**
native Windows environment + toolchain identities recorded; the complete
vendored engine manifest/Cargo.lock/vendor archive verified from the real
tree; the exact source package built and hashed; the built source archive
contains the packaged Rust lane (vendor archive, provenance, lock, packaged
helper) and correctly excludes `tools/`; install into an ISOLATED library
directory succeeds; `configure.win` selected the Rtools-compatible
`x86_64-pc-windows-gnu` target; the EXISTING R-native acceptance checks run
against the installed package from outside the source tree — the seven
externally anchored SHA-512/256 vectors (identical constants as
`tests/testthat/test-rust-digest.R`, sourced from `openssl`/CPython
`hashlib`), the rule-R4 base64 shape, the extendr backend probe constant,
complete registration (all ten C digest/stream/gzip routines plus the registered
`bh_extendr` dispatcher, with all four Rust operations exercised), clean load→unload→
reload, and the missing-artifact refusal (DLL renamed away ⇒ load fails,
no silent fallback); plus the negative control that removing any required
case forces the receipt status to FAIL.

**What it does NOT prove.** The full #28 semantic/conformance suite (Linux/
macOS CI owns that), network-denied installation on Windows (the Linux
netns lane owns that mechanism), CRAN readiness (R #31), G1, Tool Shed/
registry matters, or any dependency retirement. `tools/selftest_windows_
config.R` is the earlier MOCKED configuration control — a different
artifact; this probe supersedes it for packaging evidence but neither
claims the other's ground.

The probe exports exact `HEAD` bytes into a disposable source tree before
building, so checkout filters do not change the built bytes and the caller's
tracked/untracked work is never removed or reset. Build, library and outside
working directories are fresh; quoted paths with spaces are exercised. A failed
install cannot be replaced by a pre-existing root archive or installed package.
The subprocess runner checks the DLL registration table, explicitly proves both
namespace and DLL removal before reload, and checks DLL renames succeeded before
the missing-artifact control. Portable controls run before native qualification:
`Rscript tools/selftest_windows_qualification.R`. Their success is not a Windows
execution receipt.

**Known residual gap:** GitHub's `windows-latest` image is the only Windows
runner available to agents here; it is a native (non-emulated) AMD64
environment with the runner-selected R/Rtools + rustup stack (Rtools45 in the
preserved receipt; current versions are recorded, not assumed). If a specific
Rtool version or machine-class qualification beyond that image is required,
that names a concrete runner ask for David.

New workflow receipts use run/attempt-specific files under `runner.temp`.
Cancelled/skipped probes do not upload; failures can retain fresh FAIL receipts
for diagnosis. The tracked snapshot is never a fallback. A direct local probe
invocation writes to R's temporary directory unless `R29_WINDOWS_RECEIPT` is set.
The checkout is pinned to the reviewed PR SHA and the native R verification step
requires the generated receipt's `commit.head` to equal that SHA.

The Windows GNU link retains the measured `--allow-multiple-definition`
workaround for the ProcessPrng/RtlGenRandom import-alias conflict. The flag is
broader than the measured alias; narrowing it or adding symbol-level collision
auditing remains a toolchain-hardening follow-up under #29. Digest/registration
qualification does not establish that every future duplicate symbol is harmless.
Historical `-dirty` descriptions are preserved as executed; the cause of the old
marker was not independently established here. No historical commit explanation
is rewritten. Superseded/cancelled runs never establish current-head qualification.
