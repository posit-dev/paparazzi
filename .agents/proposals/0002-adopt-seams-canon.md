---
title: Adopt Seams Canon
description: Read for the decisions and dispositions behind paparazzi's initial canon.
status: accepted
created: 2026-12-03
accepted: 2026-12-03
source: operator interviews and targeted project-history review during seams adoption
---

# Proposal: Adopt seams canon

- **Related:** [Initial package design](0001-initial-paparazzi-design.md)

## Summary

Establish paparazzi's initial vision, principles, and invariants so maintainers and agents can distinguish accepted intent from current-system memory and workflow procedures. The canon comes from concrete past decisions and the operator's own wording.

## Motivation

Project intent and contracts were spread across the initial design record, `AGENTS.md`, `.agents/TESTING.md`, and the retired orchestrator workflow. Those sources mix durable preferences with API details, current behavior, and procedures. A small, explicitly accepted canon gives future work a stable source of direction without turning historical notes into rules.

## Agreed

- **R and test mechanics.** Keep error attribution structural, test behavior rather than metadata, and avoid wall-clock-coupled assertions.
- **Recording presentation.** Recorded presentation never changes page semantics, and staging has no DOM effects before a staged capture.
- **Documentation and agent workflow.** Visual review and commit/PR conventions belong in `AGENTS.md`, not canon.
- **API design details.** Non-essential arguments are named, `target` placement is consistent, public names use reference-ecosystem vocabulary, and settle loops are bounded with explicit fallback behavior that does not weaken contract-violation errors.
- **Defaults and advanced control.** Each function should offer arguments that let advanced users tune behavior they care about, but defaults must produce reasonably good behavior without forcing any user through a painful tweaking process.
- **Polished presentation.** Tolerate client-side complexity when it improves what users see. Cursors and magical movement are worthwhile for recordings, but that staging is turned off for fully non-interactive testing.
- **Modern idiomatic R.** Follow tidyverse patterns and use modern idiomatic R, including purrr helpers and rlang.
- **Dual chaining interface.** Pipe-based chaining is an invariant, and the underlying R6 interface must support method chaining just as ergonomically. The dual functional/object-oriented approach should feel natural in either paradigm. Terminal results may be exceptions.
- **Interpretable test failures.** The standing ranking is “interpretable failures over additional coverage.” Tests add weight to the system; highly complicated flaky tests cost hours of debugging when the problem lies largely in how the test was written. No coverage gain justifies keeping a test whose failure first requires investigating the test itself. Such a failure must be informative, and the test is worse than no test when it distracts and wastes effort. This supports both a principle and a checkable invariant.
- **Coherent API families.** Group related functions by behavior and expectations so users can reuse shared mental models. Every `act_*` function is similar, as are the `set_*` functions and other API families. This organization makes a large package easier to understand and navigate. Stay close to familiar Playwright ideas while making the API feel natural in R.
- **Composable primitives.** Prefer explicit, clear primitives that compose over one-off magical functions. A proposed per-output Shiny wait was rejected because an idle wait composed with a semantic class expectation already covered the practical need. A correct generic helper would also require delivered-since-call ordering state, adding ambiguity and ordering machinery for little gain. That rejection is a standing boundary.
- **Origin and audience.** Paparazzi grew from a long shinychat blog post that required many example apps, interaction videos, and screenshots embedded in the post. The helpers became large enough for a package because the developer-relations need was established: repeatable media in Quarto and R Markdown documents showing Shiny and web apps. The same commands also became a foundation for front-end testing through a Playwright-inspired API in R.
- Canon files live directly in `.agents/design/` and change only with the operator's approval.
- Existing documents supply real decisions to discuss; they do not become canon automatically.
- Each principle names a preference with an acceptable opposite. Each invariant is checkable and one the operator would not trade for any gain.
- The initial design proposal remains historical context, while user documentation and design overviews explain current behavior.

## Set aside

- **Cleanup-style rule.** The operator dropped the proposed `withr::defer()`-everywhere invariant entirely. Existing `on.exit()` sites, including deliberate handler cancellation, remain valid.
- **Redaction mechanics.** Target clipping and movement tracking are implementation details covered by design context and tests, not generalizable canon.
- **Visual judgment and commit metadata.** Asking the operator to review rendered UI and keeping commit/PR conventions in `AGENTS.md` are workflow instructions, not invariants.
- **Bold-heading prohibition.** The operator does not want a rule about bold Markdown in user-facing headings recorded in canon.
- **Native `missing()` as an invariant.** Avoiding sentinel parameters and alternate helpers happened naturally rather than as a binding rule, so it stays out of canon.
- **Specific `pz_find*()` context mechanics.** Returning context visibly, avoiding page-object mutation, and keeping scope chain-local are reversible API choices, not canon. The operator is open to reversing them if sufficient evidence favors a more natural fit for the problems being solved.
- **Commit-signing canon.** The operator considers commit signing a preference but does not want it recorded in canon. The retired orchestrator's signing procedure is not promoted.
- **Bulk promotion of existing rules.** The operator reviewed canon candidates individually rather than inheriting them wholesale from SPEC.md, TESTING.md, or ORCHESTRATOR.md.
- **Product implementation.** This proposal changes accepted intent only; it selects no production code work.

## Open questions

None.

## Accepted canon

The living canon files are:

- [Vision](../design/vision.md)
- [Principles](../design/principles.md)
- [Invariants](../design/invariants.md)

The accepted inline drafts are preserved in commit `7d17403`. These files are the living record from this point forward; future canon changes require operator-accepted proposals.

## Work completed

Created the three canon files and added their entries to `.agents/design/index.md`. No production code changes were selected.

The separately reviewed `.agents/design/overviews/system.md` remains current-system memory, not canon.
