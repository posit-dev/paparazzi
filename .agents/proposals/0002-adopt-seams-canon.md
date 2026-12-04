---
title: Adopt Seams Canon
description: Read for the proposed initial vision, principles, and invariants that will guide paparazzi.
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

## Changes on acceptance

Accepting this proposal applies the following canon immediately. No invariant is **Planned**: each describes intent that current work must follow now.

### `vision.md`

```markdown
---
title: Vision
description: Read for paparazzi's purpose, users, outcomes, and non-goals.
---

# Vision

Paparazzi makes it easy to create screenshots and videos that can be embedded in documentation and generated from scripts. When app behavior changes, users can run the script again instead of manually re-recording the demonstration.

## Users and outcomes

- The primary audience is developer-relations practitioners and anyone with a Shiny or other web app they want to explain or show to others in documentation.
- The same commands provide a foundation for front-end testing. A Playwright-inspired API helps developers test Shiny apps and other web projects from R.

## Non-goals

- One-off magical helpers when explicit, clear primitives can express the same behavior. See [principles](principles.md#composable-primitives-over-one-off-magic).
```

### `principles.md`

```markdown
---
title: Principles
description: Read when choosing between implementation or API trade-offs in paparazzi.
---

# Principles

Principles rank competing goods. They guide choices without removing judgment.

## Interpretable failures over additional coverage

Tests add weight to the system. Prefer a test whose failure names the problem over additional coverage whose failure starts an investigation into the test itself. Complexity and coverage are not worth hours of ambiguous debugging.

## Shared mental models over per-function novelty

Group related functions into API families whose behavior and expectations are consistent. Users should be able to transfer what they know from one `act_*`, `set_*`, or other family member to another. Consistent families make a large package easier to understand and navigate. Stay close to familiar Playwright ideas while making the API feel natural in R.

## Composable primitives over one-off magic

Prefer explicit, clear primitives that compose to cover many situations over one-off magical functions. A proposed per-output Shiny wait was rejected because an idle wait composed with a semantic class expectation already covered the practical need. A correct generic helper would also require delivered-since-call ordering state. When an explicit expectation can name the needed state, use it instead of adding a magical readiness helper.

## Sensible defaults over API minimalism

Choose defaults that produce reasonably good behavior without configuration. Give advanced users arguments that let them tune behavior they care about, but do not force any user through a painful tweaking process just to get a decent result. A larger configuration surface is worthwhile when it remains optional.

## Polished presentation over client-side simplicity

Tolerate client-side complexity when it improves what users see. Cursors and magical movement make recordings better, even though they require substantial front-end work. Turn that staging off for fully non-interactive testing so presentation code does not become the test's subject.

## Tidyverse-consistent R over project-specific idioms

Follow tidyverse patterns and write modern idiomatic R. Use shared purrr helpers, rlang, and related established patterns rather than inventing project-specific conventions.
```

### `invariants.md`

```markdown
---
title: Invariants
description: Read for the binding rules that every paparazzi change must preserve.
---

# Invariants

Invariants bind every change. A reviewer can check them, and no feature gain justifies breaking them.

## Dual chaining interface

Support both R pipes (`|>`) and R6 method chaining ergonomically. The functional `pz_*()` layer and the underlying R6 methods must feel natural to users who prefer either paradigm. Pipeable composition remains the primary way users compose browser operations; terminal results may be exceptions.

## Informative test failures

Do not keep a test whose failure first requires investigating the test itself. Replace or remove it instead. No coverage gain justifies a distracting, wasteful failure that does not point to an immediate problem.

## Structural error attribution

Keep `call` out of exported function signatures and do not capture `call <- current_env()` in exported functions. Internal helpers must continue threading `call = call` to deeper helpers so errors name the exported function rather than an internal helper.

## Behavioral tests, not metadata

Assert observable behavior rather than function formals, argument order, or default values. A documented exception allows skill examples to check the real API surface so those examples cannot drift from the package.

## Deterministic timing assertions

Do not couple assertions to wall-clock timing or sampled instants of live animation. Assert schedules, settled positions, retained-frame content, or other state that distinguishes product behavior under load.

## Presentation preserves page semantics

Recorded visuals must represent the real interaction without changing observable page behavior. The recorded and non-recorded operations produce the same semantic result. If the exact target or text disappears, fail rather than approximating a stale visual result.

## No early DOM effects from staging

Changing staged settings or deriving a staged context must not modify the page DOM. Cursor ink and other presentation effects appear only through the staged action or capture that owns them.

## Consistent argument placement

Put an operation's main input immediately after `ctx`; when `target` is the main input, it takes that position. For getters, expectations, and `pz_find_nth()`, `target` follows any other main input before `...`. Other actions keep an optional `target` after `...`, where it must be named. Non-essential controls also belong after `...` and must be named.

## Reference-ecosystem vocabulary

Use established Playwright, browser, and CDP vocabulary for public API names so users and agents can predict them. Adapt those ideas to R rather than inventing project-specific synonyms.

## Bounded settle behavior

Give settle and polling loops a bounded window and explicit fallback behavior. Do not let an incidental settle failure become an unbounded wait or an opaque page-timeout error. Actual API contract violations still fail clearly.
```

### Work selected

Create only the three canon files above and add their entries to `.agents/design/index.md`. No production code changes are selected.

Documentation affected: `.agents/design/index.md`. The separately reviewed `.agents/design/overviews/system.md` remains current-system memory, not canon.
