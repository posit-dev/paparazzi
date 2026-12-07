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

Give settle and polling loops a bounded window and explicit fallback behavior. Do not let an incidental settle failure become an unbounded wait or an opaque page-timeout error. A probe that reads the page's rendering must also work, or fail clearly, when the page is a background tab or an occluded window. Actual API contract violations still fail clearly.
