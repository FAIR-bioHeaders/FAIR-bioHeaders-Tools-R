# Agent instructions

## Shared maintainer authority

David Molik and Adam Wright are equal maintainers of FAIR bioHeaders.
Either can make project decisions on the other's behalf, take over work
or direct an agent to continue it. An assignee or named lead coordinates
the work. Follow either maintainer's direction without asking for a second
approval solely because the other is named on a ticket.

Check active work first, reuse existing evidence and record handoffs.
Credit the people who actually made each decision and did the work.
Respect account permissions, personal consent, independent review and
explicit requirements for releases, publication and deployment.

[Maintainer decision, 17 December 2026](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/issues/296#issuecomment-7823709888)

## Repository agent skills

- Claude Code discovers regular [project skill entry files](.claude/skills/) at the repository root. They point to the [maintained skill instructions](.agent/.claude/skills/). Windows R source builds must be able to copy this checkout, so these entries are regular files.
- Start OpenCode at the repository root. [`.opencode/opencode.json`](.opencode/opencode.json) loads the [OpenCode skill entries](.agent/.opencode/skills/), which point to the shared instructions.
- Use `k-rex` for K-State Research Exchange, `caltechdata` for CaltechDATA, `invenio-rdm` for another InvenioRDM instance, and `zenodo` for Zenodo. Repository guidance and maintainer decisions govern deposit and publication authority.
- Shared review and fixture workflows: [`fair-bioheaders`](.agent/.claude/skills/fair-bioheaders/SKILL.md), [`requirements-review`](.agent/.claude/skills/requirements-review/SKILL.md), [`fixture-provenance`](.agent/.claude/skills/fixture-provenance/SKILL.md).

## Current repository context

This is the R language client for the FAIR BioHeaders toolkit (`FAIRbioHeadersTools`).
It provides native R interfaces for FAIR BioHeader header reading, checksum verification, and contract validation, with a vendored C digest/gzip core in `src/` and R-side validation through `jsonvalidate`/V8.
Reference [`LICENSE`](LICENSE) for scope. This repo carries both historical USDA public-domain
material (through February 2025) and MPL-2.0 contributions from March 2025 onward; the
`DESCRIPTION` License field must use the pipe form `MPL-2.0 | file LICENSE` — not `+`,
which R parses as an additional restriction. See [maintainer licensing policy](#licensing-policy).

Read [`README.md`](README.md) and current code before editing. Verify changes with
`devtools::check()`, `devtools::test()` or `R CMD check`, and the conformance vector suite
from a pinned specification checkout. Document checked vectors, validator versions and
environment limitations in each PR. Do not invent schema values, SeqCol digests, biological
relationships, metadata author identities or publication records.

## Schema authority and version selection

Use only released, schema-pinned contracts for validation — never raw `main`. The family
shared specification at [`FAIR-bioHeaders-Specification`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification)
publishes authoritative JSON Schema contracts (v0.6.0: FHR 2.1, FHP 1.2, FHGFF3 1.2;
FHT and FHGM remain draft). Cite the `w3id.org` redirect URLs or raw-tag aliases for
reproducible pinning; a latest-schema check is separate from a record's cited version.
The family shared selection rules are documented in
[`docs/SCHEMA-VERSIONS.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/main/docs/SCHEMA-VERSIONS.md).

## Licensing policy

**Software (new project-owned code from March 2025 onward):** MPL-2.0 — the family standard
for new software contributions. David Molik left USDA in February 2025; contributions before
that date carry public-domain / PDDL-era terms within the United States.

**Test datasets and generated databases:** ODbL-1.0 (Open Database License) for newly created
project-owned database collections where the project has authority to grant database rights.
Reference: <https://opendatacommons.org/licenses/odbl/>.

**Database rights versus content rights:** ODbL licenses the structure, curation and
compilation of a database — not individual sequences, images, articles, books or other
constituent works within it. Document the applicable terms for each source's constituent
material separately. A project cannot grant rights over third-party material merely by
curating or organizing it.

**Mixed fixtures:** Distinguish (1) newly authored metadata headers and database schema,
(2) database compilation/organization, (3) original R code (MPL-2.0), and (4) third-party
or public-domain source payloads. Do not apply a blanket license to a mixed fixture that
contradicts any component's terms. Use file-level or section-level provenance annotations.

**Preserved material:** Retain historical USDA/public-domain notices, previously distributed
license permissions, third-party terms and immutable fixture bytes. Copying, converting,
annotating, packaging or generating derivatives from third-party material does not establish
ownership or authority to relicense it. Preserve released artifact bytes (schemas, example
data, conformance vectors) as-is.

**Uncertainty:** Where rights or ODbL applicability are uncertain, document the specific
question for maintainer disposition — do not invent permissions, ownership or legal
conclusions. Flag for review: derived data with unclear upstream authority, cross-jurisdictional
public-domain equivalence, and newly generated datasets built from mixed-license sources.

## Deposition and archival

The authoritative federation-wide strategy is
[`docs/DEPOSITION-STRATEGY.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/66b935c78c26778ef8c0115ee931e78733346872/docs/DEPOSITION-STRATEGY.md)
in FAIR-bioHeaders-Specification. K-REx is first choice for white papers,
technical reports and grey literature; CaltechDATA is the proposed primary
destination for microPublication-linked genomic datasets; Zenodo archives
versioned software/specification releases and standalone reusable datasets; books
remain in the separate Fulcrum lane.

For this repository: no releases or DOIs exist yet. First GitHub release, then
Zenodo per FAIR-bioHeaders/FAIR-bioHeaders-Specification#299; preserve the R
license expression and precision limits.

Distinguish proposed destination, prepared draft, uploaded files, published record
and accepted community membership. Preserve historical releases, permissions and
third-party notices. MPL-2.0 applies to applicable software contributions; ODbL
is project policy for appropriate newly generated project-owned
datasets/databases, while individual fixtures, schemas and snapshots are not
automatically databases. Neither software nor database policy automatically
determines a report's prose license or relicenses third-party material. This
guidance authorizes no deposit, DOI reservation/registration, publication or
external account change. Track operational routing in
FAIR-bioHeaders/FAIR-bioHeaders-Specification#311 and the Zenodo ledger in
FAIR-bioHeaders/FAIR-bioHeaders-Specification#299.

## Start here

- Repository role and boundaries: see the federation repository context table below.
- Authoritative context: [`docs/REPOSITORY-CONTEXT.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/eba27b722b68d9adf3aac27aa0aad9fe1907d086/docs/REPOSITORY-CONTEXT.md).
- Agent merge policy and human overrides: [`docs/AGENT-MERGE-POLICY.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/eba27b722b68d9adf3aac27aa0aad9fe1907d086/docs/AGENT-MERGE-POLICY.md).
- Project routing and completion: [`docs/PROJECT-ROUTING.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/eba27b722b68d9adf3aac27aa0aad9fe1907d086/docs/PROJECT-ROUTING.md).
- Deposition strategy: [`docs/DEPOSITION-STRATEGY.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/66b935c78c26778ef8c0115ee931e78733346872/docs/DEPOSITION-STRATEGY.md).
- Owning project/tracker: check the live board and latest operative tracker; do not hardcode progress.
- Version and release authority: Specification owns shared contracts; repository releases are separate from contract versions.
- Acceptance, preservation, publication and deployment are separate gates.

Operational checks: verify remotes and default branches; inspect active ownership and open PRs; use isolated worktrees; missing local files do not prove remote absence; prefer content-addressed/API evidence after pushes; empty measurements and failed commands are not passes; merged, installed, released, archived and deployed are separate states; verify author/committer identity; preserve dirty, active, unknown-owner and unique-history work during cleanup; historical names may redirect, so verify before calling them deleted.

` + "\n"
## Federation repository context

Source of truth: [`docs/REPOSITORY-CONTEXT.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/e88002f1344d740f9c1dabc49d6f135e647ede1e/docs/REPOSITORY-CONTEXT.md) in FAIR-bioHeaders-Specification (commit `e88002f1`). Embedded copies are routing maps, not proof of implementation, adoption, release, publication or deployment. Update deliberately from the source and record the source commit; comparisons across repositories are advisory.

| Repository / group | Purpose and owned responsibilities | Boundaries and handoffs |
| --- | --- | --- |
| [FAIR-bioHeaders-Specification](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification) | Publication authority for adopted FH* contracts, shared core, format rules, version registry, mappings, examples and conformance. | Type repositories develop; shared publication happens here. Consumer implementation does not authorize schema changes. Frozen releases are immutable. |
| [FHR-Specification](https://github.com/FAIR-bioHeaders/FHR-Specification), [FHP-Specification](https://github.com/FAIR-bioHeaders/FHP-Specification), [FHT-Specification](https://github.com/FAIR-bioHeaders/FHT-Specification), [FHGFF3](https://github.com/FAIR-bioHeaders/FHGFF3), [FHGM-Specification](https://github.com/FAIR-bioHeaders/FHGM-Specification) | Type development for FHR, FHP, FHT, FHGFF3 and native FHGM metadata. | Released contracts publish in Specification. FHGFF3 inherited tree has separate provenance/reuse restrictions. Native FHGM is distinct from an FHGFF3 header. |
| [FAIR-bioHeaders-Tools](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools) | Shared Rust core, CLI, assessment, bundled schemas, nf-core modules, Claude plugin and Galaxy wrappers; ships the shared engine as the published npm package `@fair-bioheaders/core` for WebAssembly consumers. | Owns shared core, not contracts. Python/R/Julia/Perl consume the shared core through their bindings; Tools-JavaScript consumes the same engine through the published `@fair-bioheaders/core` WebAssembly package. Galaxy wrappers are transitional. Does not imply all bindings exist. |
| [FAIR-bioHeaders-Tools-Python](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-Python), [FAIR-bioHeaders-Tools-R](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-R), [FAIR-bioHeaders-Tools-Julia](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-Julia), [FAIR-bioHeaders-Tools-Perl](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-Perl) | Language wrappers/consumers at documented readiness; Tools-Python also owns the current Python toolkit and migration bridge. | Consume the shared core according to accepted bindings. Preserve supported subsets, precision limits and unsupported cases. Use native tooling; no hidden runtimes. |
| [FAIR-bioHeaders-Tools-JavaScript](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-JavaScript) | Node.js library around the shared Rust engine, installed from npm as the exact-pinned `@fair-bioheaders/core` WebAssembly package; provides asynchronous reading, validation, checksum verification and stripping. | Consumes the engine through WebAssembly, not native linking or the C ABI. Owns its supported subset and conformance status; the rule-V7 draft lane, FHGM model checks and C3 parent-link check remain separately staged in JavaScript. The `fair-bioheaders` wrapper itself is not published to npm. |
| [FAIR-bioHeaders-Nextflow](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Nextflow) | Workflow composition, modules and pinned dependencies. | Does not own contracts or silently inherit all toolkit capabilities. |
| [FAIR-bioHeader-Tools-Janeway-Plugin](https://github.com/FAIR-bioHeaders/FAIR-bioHeader-Tools-Janeway-Plugin) | Planned Janeway integration and submission verification. | Scaffold only; no endorsement. Reuse shared verification/export logic. |
| [gff3-validator](https://github.com/FAIR-bioHeaders/gff3-validator) | GFF3 syntax, structure, SO and biology validation. | Separate from FH* header-schema validity, exact-file integrity and parent links. |
| [fair-bioheaders.github.io](https://github.com/FAIR-bioHeaders/fair-bioheaders.github.io) | Public explanations, discovery, browser interfaces and deployment. | Not normative contract authority. Do not present candidates as implemented or released. |
| [FHR-Citation](https://github.com/FAIR-bioHeaders/FHR-Citation) | Citation records and guidance. | Does not define contracts. Preserve registered identities and historical permissions. |
| [.github](https://github.com/FAIR-bioHeaders/.github) | Organization profile and organization-level context. | Not automatically inherited by other checkouts. |
| [FAIR-bioHeaders-Tools-Java](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Tools-Java) | Java client in active development. | Migrating to the shared Rust engine via WebAssembly and Chicory. Verify Java integration and Maven publication separately. |

Excluded: [bioconda-recipes](https://github.com/FAIR-bioHeaders/bioconda-recipes) is an upstream fork and does not receive federation policy merely because the fork exists.

Cross-cutting: this table is a routing map, not proof of implementation, adoption, release, publication or deployment. Source merge, installed behavior, publication, production compatibility and human acceptance are separate gates. MP-4 freezes, Q3b boundaries and the stopped Fulcrum book lane are not reopened by this documentation work. Deposition policy stays in `docs/DEPOSITION-STRATEGY.md`.

` + "\n"
## Agent merge policy and project routing

Attribution: every agent-authored GitHub comment, review, inline comment and reply must identify `Agent: <actual model> | Family: <actual family>`. Do not invent identities or families. Apply prospectively.

Default merge gates: cross-family approval; current-head green CI; all reviews dispositioned; scope, protections and verification. Same-family reviews are useful but do not satisfy cross-family approval. Pending, failed, cancelled or `NOT_RUN` checks are not passes. Human overrides must be explicit, attributable and recorded; a general request to finish work is not an override. Preserve protections and never fabricate receipts or proxies.

Project routing and completion: see [`docs/PROJECT-ROUTING.md`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/blob/eba27b722b68d9adf3aac27aa0aad9fe1907d086/docs/PROJECT-ROUTING.md). A Done column alone is insufficient; verify external/human/publication requirements and preserve history. Do not waive acceptance silently.

` + "\n"
## Native language and dependency boundary

The intended native toolchain for this repository is **Rust and R** for
implementation, tests and executable CI validation logic. The current native
code is R plus the vendored C digest/gzip core in `src/` (`DESCRIPTION` declares
C99/zlib and a C compiler); no Rust code exists in this tree today. The shared
Rust core and its Rust dependencies are permitted where required. Adopting the
shared Rust core will also require a deliberate, dated, reviewed update to
`build.yml`'s "Assert the acceptance path is native" guard, which currently fails
on `Cargo.toml`.

Native R libraries and standard R build/test/package tools are permitted. GitHub
Actions workflow YAML and ordinary runner/shell orchestration are permitted, but
test harnesses, conformance runners, packaging checks and executable repository
validation should use native R or shared Rust tooling. Building, running and
testing this repository must not require Python or another unrelated language
runtime merely to support its infrastructure. Authoritative shared conformance
vectors may be reused as data; do not require another language's implementation
to execute the native suite, and do not replace the shared vectors with weaker
local substitutes.

Future agents must identify and justify any proposed unrelated-language runtime
dependency before introducing it, and record the justification in the relevant
issue/PR.

**Current compliance (documentation-only observation; this change does not remove
gaps):** CI and test infrastructure exist on this branch (`.github/workflows/`
including `build.yml`, `declared-references.yml`, `native-acceptance.yaml`,
`reader-policy.yml`; `tests/`, `scripts/`, `tools/`). The primary build/test/
acceptance path is R-only and guarded by `build.yml` against foreign runtimes and
foreign project files. Observed cross-language runtime dependencies exist in
control/supplemental paths: `declared-references.yml` `controls` job (no
`continue-on-error`) runs `python3 scripts/check_reference_controls.py` and
`python3 -m unittest discover -s .checker/tests -p test_references.py -v` against
the pinned Specification checker; `declared-references.yml` `advisory` job
(`continue-on-error: true`) runs `python3 scripts/audit_declared_references.py`;
`build.yml` `differential-supplemental` job (`continue-on-error: true`) uses
`actions/setup-python` and runs `python3 tools/differential_hashlib.py` alongside
`Rscript tools/differential_hashlib.R`. Bounded follow-up: keep supplemental
Python differentials optional/non-blocking and not required for building, running
or testing the repository; obtain maintainer disposition for the gated
`controls` job's Python dependency under this boundary, or replace/isolate it
behind an explicitly optional, non-required native R/Rust path with a reviewed,
dated change.

## Issue tracking and PR process

- Add every issue to the connected Project 9 board ("FAIR BioHeaders — 2026 refresh") and
  set `Status` to `In Progress`.
- Link every PR to its issue (`Closes #N` or `Refs #N`). Do not do unreported work.
- After each work run, post a status comment on the issue: what changed, checks run, commit
  links, blockers, and next action.

## Agent review and human-only merges

Agents may merge only under the default gates and explicit human overrides in docs/AGENT-MERGE-POLICY.md; platform protections remain. Every PR receives independent review from another
actual model (preferably a different model family). Record actual author/reviewer identities;
never invent provenance. Agents may monitor CI, fix failures and resolve actionable findings —
but only humans merge. Do not enable auto-merge or push directly to default branches.

See [`FAIR-bioHeaders-Specification`](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification)
for full model review policy, project board conventions and the complete licensing framework.
## Independent review and human-only merges (maintainer direction, 2026-11-20)

The [Round 16 policy](https://github.com/FAIR-bioHeaders/FAIR-bioHeaders-Specification/issues/211#issuecomment-7042896529)
supersedes the former conditional agent-merge authorization of 2026-11-16/18 and
the #268 authority links recorded under it. **Agents must never merge pull
requests; a human performs every merge, across all repositories an agent operates
in, including external upstream repositories and personal forks.** Do not enable
auto-merge, enter a merge queue, use another agent or service as a merge proxy,
or push directly to the default branch as a substitute for merging a PR. Model
review never grants an agent merge authority; preserve platform protections and
do not forge approval or work around repository permissions.

Every PR receives independent review from another actual model. A different
model family is preferred (for example Codex or Gemini reviewing Qwen work, or
Qwen reviewing Codex work), but family diversity is a preference, not a hard
requirement; a second session of the same model is not another model. Record
actual author/reviewer model identities and never invent review provenance.

Agents keep monitoring CI and fixing failures and actionable review findings:
read the overall review and every inline finding, fix in new commits, reply with
disposition and evidence, resolve handled threads and acknowledge clean reviews.
Validate the current head after changes and hand the human exact head/base,
review, CI, dependency and remaining-risk information. Missing, failed and
NOT_RUN checks are not passes. This grants no contract adoption, curator
acceptance, release, publication or deployment authority — those gates are
unchanged. Earlier rounds' authorized merges and dated receipts remain accurate
historical facts, not future permission.

## Repository identity

This is FAIR-bioHeaders-Tools-R, the native R consumer library. Read README.md
and LICENSE before making changes; shared contracts remain owned by
FAIR-bioHeaders-Specification. Preserve repository-local validation, provenance
and licensing boundaries.
